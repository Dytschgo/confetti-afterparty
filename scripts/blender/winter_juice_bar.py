"""The Last Sip: the juice bar of the Winter Garden, with its press.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -noaudio \
    --python-exit-code 1 -P scripts/blender/winter_juice_bar.py

Godot metres, +Y up, the bar faces +Z and stands on a footprint of 2.40 x 1.30.
maps/winter/works.gd turns the wheel, lowers the plate, fills the four cylinders
(at JARS, 0.112 round and 0.60 high) and writes the three signs, so those places
are fixed. Colours follow polish_winter.py: the alpha is the finish index of
maps/winter/craft.gd.
"""
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector as V

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from polish_winter import (BRONZE, DEEP, EDGE, GOLD, GREENS, INK, IVORY, JADE, MALACHITE, Paint,  # noqa: E402
                           bez, blade, ink, mix, n3, shade, ship)
from hero_winter_ocean_tidal import UP, X, Z, ortho  # noqa: E402
from winter_works import FROST, JUICE, badge, petal  # noqa: E402

JARS = (-.94, -.62, .62, .94)
TOP = .925
OAK, OAK_DARK, OAK_PALE = ink("a4683a"), ink("6f4022"), ink("c98f56")
STEEL = ink("c9d6d8", .5)
LACQUER = ink("17706c")
PRIMER = ink("7f9c86")
ORANGE, LEMON, LIME, BERRY = ink("ff9420"), ink("ffd23c"), ink("7fc23a"), ink("d8203c")
PITH = ink("fff0cf")
LINEN = ink("f3e6cc")


class Bar(Paint):
    def ring(self, rows, hx, hz, r, at=(0, 0, 0), n=5, cap=None):
        """A moulding carried round a rounded rectangle: rows of (inset, height, colour above)."""
        at = V(at)
        start = len(self.m)
        pts = []
        for inset, y, _ in rows:
            rr = max(.002, r - inset)
            for q, (sx, sz) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
                c = V((sx * (hx - inset - rr), y, sz * (hz - inset - rr)))
                for i in range(n):
                    a = pi / 2 * (q + i / (n - 1))
                    pts.append(at + c + V((cos(a) * rr, 0, sin(a) * rr)))
        m = 4 * n
        faces = [(i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j)
                 for i in range(len(rows) - 1) for j in range(m)]
        faces = [f[::-1] for f in faces]
        self.poly(pts, faces, rows[0][2])
        for i in range(len(rows) - 1):
            for j in range(m):
                self.m[start + i * m + j] = rows[i][2]
        if cap:
            y = rows[-1][1]
            ring = [at + V((p.x, y, p.z)) for p in (q - at for q in pts[-m:])]
            self.poly(ring, [tuple(range(m))[::-1]], cap, False)

    def face(self, c, u, v, w, h, nu, nv, col, paint):
        """A flat panel fine enough to carry painted wear; paint gets 0..1 twice and the place."""
        c = V(c)
        grid = [[c + u * w * (j / nu - .5) + v * h * (i / nv - .5) for j in range(nu + 1)] for i in range(nv + 1)]
        start = self.mark()
        self.sheet(grid, col, False)
        for i in range(nv + 1):
            for j in range(nu + 1):
                self.over[start + i * (nu + 1) + j] = paint(j / nu, i / nv, grid[i][j])

    def frame(self, c, u, v, n, w, h, t, d, col, inner=None):
        """A mitred picture frame with a sloped inner lip."""
        c = V(c)
        rows = [(0, 0, col), (0, d, col), (t * .55, d, inner or col), (t, d * .35, col)]
        pts, faces, cols = [], [], []
        for inset, out, k in rows:
            for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                pts.append(c + u * su * (w / 2 - inset) + v * sv * (h / 2 - inset) + n * out)
        for i in range(3):
            for j in range(4):
                faces.append((i * 4 + j, i * 4 + (j + 1) % 4, i * 4 + 4 + (j + 1) % 4, i * 4 + 4 + j))
                cols.append(rows[i][2])
        self.mpoly(pts, faces, cols, False)

    def chip(self, at, u, v, r, col, seed, n=7):
        """Bare metal or primer where the lacquer has gone."""
        rnd = Random(seed)
        at = V(at)
        rim = [at + (u * cos(tau * i / n) + v * sin(tau * i / n)) * r * rnd.uniform(.45, 1.2) for i in range(n)]
        self.poly(rim, [tuple(range(n))], col, False)

    def screw(self, at, axis, r=.009, col=EDGE):
        self.turned(at, [(r, 0, col), (r, r * .45, col), (r * .6, r * .8, col), (0, r * .85, col)], 8, axis)

    def nut(self, at, axis, r, h, col=GOLD):
        """A hexagonal union nut round a pipe."""
        self.turned(at, [(r * .86, -h / 2, col), (r, -h * .36, col), (r, h * .36, col), (r * .86, h / 2, col), (0, h / 2, col)], 6, axis)


def wood(p, seed=0.0, col=OAK):
    g = .5 + .5 * n3(V((p.x * 14, p.y * 2.2, p.z * 14)), 1.0, seed)
    return shade(mix(OAK_DARK, mix(col, OAK_PALE, .25), .35 + .65 * g), 1.0)


# ------------------------------------------------------------------ fruit

def basis(axis):
    u, v, w = ortho(V(axis))
    return u, w, v


def orange(k, c, r, axis=UP, hue=ORANGE, seg=16, rows=11, seed=1, leaf=False):
    """Peel with pores, a dimpled crown and the green star where the stalk was."""
    c, axis = V(c), V(axis).normalized()
    u, v, w = ortho(axis)
    start = k.mark()
    rings = [[c - w * r * .93]]
    for i in range(1, rows):
        th = pi * i / rows
        # The crown sinks a little; so does the flower end.
        dip = 1 - .10 * max(0, cos(th)) ** 14 - .06 * max(0, -cos(th)) ** 14
        rings.append([c + ((u * cos(tau * j / seg) + v * sin(tau * j / seg)) * sin(th) - w * cos(th) * .95 * dip) * r
                      * (1 + .012 * ((i * 7 + j * 5) % 3 - 1)) for j in range(seg)])
    rings.append([c + w * r * .86])
    k.rings(rings, hue)

    def peel(p):
        d = (p - c).normalized()
        t = .5 + .5 * n3(p * 1.0, 34.0, seed)
        q = mix(shade(hue, .84), mix(hue, LEMON, .30), t)
        return mix(q, GREENS[2], .55 * max(0, d.dot(w) - .78) / .22)
    k.tint(start, peel)
    top = c + w * r * .87
    for i in range(5):
        a = tau * i / 5
        d = u * cos(a) + v * sin(a)
        s = -u * sin(a) + v * cos(a)
        k.poly([top + w * r * .03, top + d * r * .09 + s * r * .05 + w * r * .05, top + d * r * .22 + w * r * .06,
                top + d * r * .09 - s * r * .05 + w * r * .05], [(0, 1, 2, 3)], GREENS[0], False)
    k.turned(top, [(r * .045, 0, OAK_DARK), (r * .04, r * .11, OAK), (0, r * .11, OAK)], 6, w)
    if leaf:
        for s in (-1, 1):
            d = (u * s + v * .35 * s + w * .35).normalized()
            petal(k, top + w * r * .06, d, w, r * 1.05, r * .30, GREENS[1 if s > 0 else 3], r * .10, 5)


def slice_face(k, c, r, axis, hue, parts=10):
    """The cut face of a citrus: rind, pith and parted, juicy segments."""
    c, axis = V(c), V(axis).normalized()
    u, v, w = ortho(axis)
    k.turned(c, [(r, -r * .02, hue), (r * .965, r * .02, PITH), (r * .87, r * .028, PITH), (0, r * .02, PITH)], 26, w)
    for i in range(parts):
        a0, a1 = tau * (i + .06) / parts, tau * (i + .94) / parts
        am = (a0 + a1) / 2

        def on(a, q, h):
            return c + (u * cos(a) + v * sin(a)) * r * q + w * r * h
        pts = [on(am, .10, .045), on(a0, .50, .05), on(a0 + .03, .80, .045), on(am, .85, .045), on(a1 - .03, .80, .045),
               on(a1, .50, .05), on(am, .55, .085)]
        start = k.mark()
        k.poly(pts, [(0, 1, 6), (1, 2, 6), (2, 3, 6), (3, 4, 6), (4, 5, 6), (5, 0, 6)], hue)
        for q, f in enumerate((.55, .12, .0, .08, .0, .12, .35)):
            k.over[start + q] = mix(shade(hue, .93), LEMON, f + .1 * (i % 2))
    # A few pips by the core.
    for i in range(3):
        a = tau * (i * 3 + .5) / parts
        d = u * cos(a) + v * sin(a)
        k.ellipsoid(c + d * r * .27 + w * r * .07, (r * .035, r * .03, r * .07), PITH, 6, 4, (v, w, d))


def half(k, c, r, axis, hue):
    """Half a fruit lying on its back, cut side along axis."""
    c, axis = V(c), V(axis).normalized()
    rows = [(0, -r * .93)] + [(r * sin(pi * i / 14), -r * .95 * cos(pi * i / 14)) for i in range(1, 7)] + [(r, 0)]
    start = k.mark()
    k.lathe(c, rows, hue, 20, axis)
    k.tint(start, lambda p: mix(shade(hue, .82), mix(hue, LEMON, .3), .5 + .5 * n3(p, 34.0, 4)))
    slice_face(k, c, r, axis, hue)


def lemon(k, c, r, axis, hue=LEMON, seed=2, seg=14):
    c, axis = V(c), V(axis).normalized()
    rows = [(0, -1.32), (.13, -1.30), (.22, -1.17), (.52, -.98), (.82, -.62), (.97, -.2), (.98, .15), (.86, .56), (.58, .92),
            (.25, 1.13), (.14, 1.22), (.10, 1.36), (0, 1.38)]
    start = k.mark()
    k.lathe(c, [(a * r, b * r) for a, b in rows], hue, seg, axis)
    k.tint(start, lambda p: mix(mix(shade(hue, .84), hue, .5 + .5 * n3(p, 40.0, seed)), GREENS[2],
                                .5 * max(0, abs((p - c).dot(axis)) / r - 1.0)))


def strawberry(k, c, r, axis, seed=0):
    """Tip along -axis, seeds in rows, a ruff of leaves."""
    c, axis = V(c), V(axis).normalized()
    u, v, w = ortho(axis)
    rows = [(0, -1.45), (.30, -1.30), (.62, -.92), (.88, -.42), (1.0, .10), (.93, .48), (.62, .74), (0, .78)]
    start = k.mark()
    k.lathe(c, [(a * r, b * r) for a, b in rows], BERRY, 14, w)
    k.tint(start, lambda p: mix(shade(BERRY, .82), mix(BERRY, ink("ff6a4e"), .45),
                                min(1, max(0, .45 + .45 * (p - c).dot(w) / r + .3 * n3(p, 30.0, seed)))))
    for row, (q, h, slope, n) in enumerate(((.50, -1.08, .75, 5), (.78, -.66, .55, 7), (.96, -.15, .18, 8), (.97, .32, -.22, 8))):
        for i in range(n):
            a = tau * (i + .5 * (row % 2)) / n
            d = u * cos(a) + v * sin(a)
            nn = (d - w * slope).normalized()
            s = -u * sin(a) + v * cos(a)
            t = nn.cross(s)
            p = c + d * r * q + w * r * h + nn * r * .015
            k.poly([p + s * r * .05, p + t * r * .10, p - s * r * .05, p - t * r * .10, p + nn * r * .05],
                   [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], LEMON)
    for i in range(7):
        a = tau * i / 7
        d = u * cos(a) + v * sin(a)
        petal(k, c + w * r * .72, (d + w * .10).normalized(), w, r * .92, r * .24, GREENS[1], -r * .20, 4)
    k.tube([c + w * r * .74, c + w * r * 1.05 + u * r * .06, c + w * r * 1.32 + u * r * .2], r * .06, GREENS[2], 5)


def raspberry(k, c, r, axis, seed=0):
    c, axis = V(c), V(axis).normalized()
    u, v, w = ortho(axis)
    for row, (q, h, n) in enumerate(((.0, -1.0, 1), (.48, -.78, 5), (.78, -.32, 8), (.86, .18, 8))):
        for i in range(n):
            a = tau * (i + .5 * (row % 2)) / n
            p = c + (u * cos(a) + v * sin(a)) * r * q + w * r * h
            k.ellipsoid(p, (r * .31,) * 3, mix(ink("c21a4b"), ink("f0507a"), ((i * 5 + row + seed) % 4) / 5), 6, 3)


def ice_cube(k, c, s, seed):
    rnd = Random(seed)
    a, t = rnd.uniform(0, tau), rnd.uniform(-.5, .5)
    u = V((cos(a), t, sin(a))).normalized()
    b, d, w = ortho(u)
    k.block(c, (s, s * .92, s * .96), mix(ink("bfeaff"), FROST, rnd.random()), s * .16, (b, d, w))


def rose(k, c, r, axis):
    c, axis = V(c), V(axis).normalized()
    u, v, w = ortho(axis)
    pink = JUICE[1]
    for ring, (n, reach, wide, lift) in enumerate(((6, 1.0, .50, .12), (5, .74, .44, .34), (4, .48, .34, .50), (3, .27, .24, .58))):
        for i in range(n):
            a = tau * (i + ring * .37) / n
            d = u * cos(a) + v * sin(a)
            petal(k, c + w * r * (.08 + .12 * ring), d, w, r * reach, r * wide, mix(pink, ink("c93a6e"), .22 * ring), r * lift, 5)
    for i in range(4):
        a = tau * i / 4 + .4
        petal(k, c, u * cos(a) + v * sin(a), w, r * 1.35, r * .28, GREENS[i % 2], -r * .10, 4)


def mint(k, base, way, size):
    way = V(way).normalized()
    side = way.cross(UP).normalized()
    k.tube([V(base), V(base) + way * size * .5 + UP * size * .10, V(base) + way * size + UP * size * .12], size * .035, GREENS[0], 5)
    for i in range(3):
        for s in (-1, 1):
            t = .30 + .30 * i
            p = V(base) + way * size * t + UP * size * (.10 + .02 * i)
            petal(k, p, (side * s + way * .45 + UP * .25).normalized(), UP, size * (.55 - .10 * i), size * .17, GREENS[(i + (s > 0)) % 3], size * .02, 5)
    petal(k, V(base) + way * size + UP * size * .12, (way + UP * .5).normalized(), UP, size * .34, size * .12, GREENS[2], 0, 4)


# ----------------------------------------------------------------- the bar

def lacquer(seed, base=JADE, light=LACQUER):
    """Hand-rubbed lacquer: lighter in the field, dull and dark towards the edges and the floor."""
    def paint(a, b, p):
        e = min(a, 1 - a, b, 1 - b) * 2
        t = min(1, e * 3.2) * .62 + .30 * n3(p, 5.0, seed) + .16 * n3(p, 21.0, seed + 3)
        c = mix(shade(base, .70), light, t)
        return shade(c, .80 + .20 * min(1, b * 2.2))
    return paint


def counter(k):
    # Plinth with a toe line, a brass bead and the base moulding.
    k.ring([(.030, 0, INK), (.022, .020, DEEP), (.020, .088, DEEP), (.030, .100, INK), (.044, .108, GOLD), (.040, .118, EDGE),
            (.052, .130, GOLD), (.075, .136, BRONZE), (.082, .150, JADE), (.110, .172, JADE)], 1.20, .65, .05)
    # Carcass. The back is open: shelves stand in the hollow.
    w, d, low, high = 1.07, .52, .165, .845
    mid, tall = (low + high) / 2, high - low
    field = lacquer(7)
    k.face((0, mid, d), X, UP, w * 2, tall, 54, 16, JADE, field)
    for s in (-1, 1):
        k.face((s * w, mid, 0), Z * -s, UP, d * 2, tall, 26, 16, JADE, lacquer(9 + s))
    # The hollow at the back.
    inner = .04
    k.face((0, mid, inner), X, UP, w * 2 - .16, tall, 20, 8, DEEP, lambda a, b, p: shade(DEEP, .55 + .4 * b))
    for s in (-1, 1):
        k.block((s * (w - .035), mid, -.24), (.07, tall, .56), JADE, .008)
    k.block((0, mid, -.24), (.05, tall, .56), JADE, .006)
    for y in (.190, .505):
        k.block((0, y, -.235), (w * 2 - .10, .030, .545), OAK, .006)
        start = k.mark()
        k.block((0, y + .001, -.505), (w * 2 - .08, .044, .022), GOLD, .006)
    k.block((0, .822, -.24), (w * 2 - .02, .05, .56), JADE, .006)

    # Fluted corner columns, each with a base, a ringed neck and a leaf capital.
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = V((sx * 1.082, .152, sz * .532))
            k.block(c + UP * .022, (.150, .044, .150), GOLD, .010)
            k.turned(c, [(.070, .044, EDGE), (.074, .056, GOLD), (.070, .070, BRONZE), (.056, .078, GOLD), (.062, .090, GOLD),
                         (.050, .102, MALACHITE), (.047, .560, GOLD), (.056, .570, EDGE), (.050, .582, MALACHITE),
                         (.050, .596, GOLD), (.066, .640, GOLD), (0, .640, GOLD)], 16)
            for i in range(10):
                a = tau * i / 10
                e = V((cos(a), 0, sin(a)))
                k.tube([c + e * .049 + UP * .112, c + e * .0475 + UP * .550], .0072, EDGE if i % 2 else GOLD, 5, caps=False)
            for i in range(8):
                a = tau * i / 8 + .39
                e = V((cos(a), 0, sin(a)))
                petal(k, c + e * .048 + UP * .586, (UP + e * .32).normalized(), e, .070, .018, GOLD, .020, 4)
            k.block(c + UP * .662, (.150, .040, .150), GOLD, .010)

    front = .521
    # Sign: a stepped plaque with scrolled ears. The words stand at z 0.5745.
    k.block((0, .520, front + .008), (.655, .330, .030), BRONZE, .010)
    k.frame((0, .520, front + .022), X, UP, Z, .650, .325, .034, .026, GOLD, EDGE)
    k.face((0, .520, front + .036), X, UP, .590, .265, 24, 10, INK,
           lambda a, b, p: mix(shade(INK, .72), shade(INK, 1.22), .5 + .5 * n3(p, 7.0, 5)))
    k.frame((0, .520, front + .036), X, UP, Z, .560, .235, .008, .006, GOLD)
    for s in (-1, 1):
        for t in (-1, 1):
            k.screw((s * .300, .520 + t * .137, front + .047), Z, .009)
        # Ears: a spiral and a small bud.
        spiral = [V((s * (.345 + .034 * (1 - i / 22) * cos(i * .50)), .520 + .050 * (1 - i / 22) * sin(i * .50) * 1.2, front + .020))
                  for i in range(20)]
        k.tube(spiral, [.0085 - .0002 * i for i in range(20)], GOLD, 7)
        for t in (-1, 1):
            k.tube(bez(V((s * .334, .520 + t * .075, front + .016)), V((s * .37, .520 + t * .12, front + .016)),
                       V((s * .355, .520 + t * .165, front + .016)), V((s * .325, .520 + t * .160, front + .016)), 9),
                   [.009, .0085, .008, .0075, .007, .0065, .006, .0055, .009], GOLD, 7)
    # A swag of beads over and under the plaque.
    for t in (-1, 1):
        for i in range(15):
            x = -.28 + .04 * i
            k.ellipsoid((x, .520 + t * .185, front + .006), (.0085, .0085, .008), GOLD if i % 2 else EDGE, 8, 5)

    # Four enamel medallions name the juices, each in a wreathed bezel.
    for i, x in enumerate((-.86, -.52, .52, .86)):
        c = V((x, .520, front))
        k.turned(c, [(.166, 0, BRONZE), (.166, .012, GOLD), (.160, .026, EDGE), (.146, .030, GOLD), (.138, .018, JUICE[i]),
                     (.130, .018, INK), (0, .020, INK)], 40, Z)
        k.torus(c + Z * .021, .134, .0035, EDGE, Z, 36, 5)
        for j in range(20):
            a = tau * j / 20
            e = V((cos(a), sin(a), 0))
            k.ellipsoid(c + e * .153 + Z * .029, (.0075, .0075, .006), EDGE if j % 5 else GOLD, 7, 4)
        badge(k, c + Z * .026, i, .100)
        # Leaf spandrels in the corners of each bay.
        for sx in (-1, 1):
            for sy in (-1, 1):
                p = c + V((sx * .150, sy * .150, .004))
                petal(k, p, V((-sx * .25, -sy, 0)).normalized(), Z, .060, .012, GOLD, .008, 4)
                petal(k, p, V((-sx, -sy * .25, 0)).normalized(), Z, .060, .012, GOLD, .008, 4)
                k.ellipsoid(p + Z * .004, (.010, .010, .007), EDGE, 8, 5)
    # Rails above and below the row, so the bays read as joinery.
    for y in (.762, .285):
        k.tube([V((-1.02, y, front + .004)), V((1.02, y, front + .004))], .010, GOLD, 8)
    # Tambour of half-round reeds below, some of them worn through to the primer.
    rnd = Random(12)
    for j in range(46):
        x = -1.0125 + .045 * j
        col = shade(mix(JADE, LACQUER, rnd.random()), rnd.uniform(.82, 1.08))
        k.tube([V((x, .182, front + .002)), V((x, .276, front + .002))], .0185, col, 8)
        if j % 5 == 2:
            k.turned((x, .229, front + .019), [(.008, 0, GOLD), (.008, .004, EDGE), (0, .006, EDGE)], 8, Z)

    # Foot rail on four brackets, polished where shoes rest.
    rail = [V((-1.0 + .1 * i, .160 + .062, .612)) for i in range(21)]
    k.tube(rail, .017, GOLD, 10)
    for s in (-1, 1):
        k.ellipsoid((s * 1.012, .222, .612), (.024, .024, .024), EDGE, 12, 8)
    for x in (-.80, -.27, .27, .80):
        k.tube(bez(V((x, .175, .535)), V((x, .165, .590)), V((x, .175, .612)), V((x, .205, .612)), 8), .010, BRONZE, 7)
        k.torus((x, .222, .612), .0195, .006, EDGE, X, 14, 6)
        k.turned((x, .178, .526), [(.026, 0, GOLD), (.026, .008, EDGE), (0, .012, EDGE)], 14, Z)
    for x in (-.55, .02, .52):
        k.tube([V((x - .055, .222, .612)), V((x + .055, .222, .612))], .0176, EDGE, 10, caps=False)

    # Panelled ends with a towel bar on one side and hooks for tools on the other.
    for s in (-1, 1):
        n, u = X * s, Z * -s
        c = V((s * w, .515, 0))
        k.frame(c + n * .001, u, UP, n, .86, .50, .034, .020, GOLD, EDGE)
        k.frame(c + n * .001, u, UP, n, .74, .38, .012, .010, BRONZE)
        if s < 0:
            for z in (-.27, .27):
                k.turned((s * w, .690, z), [(.022, 0, GOLD), (.022, .006, EDGE), (.009, .010, GOLD), (.009, .062, GOLD), (0, .062, GOLD)], 12, n)
                k.ellipsoid((s * (w + .066), .690, z), (.015,) * 3, EDGE, 10, 7)
            k.tube([V((s * (w + .066), .690, -.27)), V((s * (w + .066), .690, .27))], .0085, GOLD, 8)
            towel(k, V((s * (w + .066), .690, .03)), n)
        else:
            k.block(c + n * .012 + UP * .185, (.020, .050, .52), OAK, .006)
            for j, z in enumerate((-.19, -.065, .065, .19)):
                p = V((s * (w + .022), .700, z))
                k.tube(bez(p, p + n * .040, p + n * .046 + UP * -.03, p + n * .030 - UP * .034, 7), .0055, GOLD, 6)
                k.ellipsoid(p + n * .030 - UP * .034, (.008,) * 3, EDGE, 8, 5)
                tool(k, p + n * .036 - UP * .030, n, j)

    # Marble: a bevelled slab with a drip groove and grey-gold veins.
    k.ring([(.105, .838, BRONZE), (.075, .842, GOLD), (.060, .850, EDGE), (.052, .858, GOLD), (.040, .862, IVORY),
            (.012, .866, IVORY), (.002, .874, IVORY), (0, .888, IVORY), (0, .902, IVORY), (.003, .914, IVORY), (.010, .922, IVORY),
            (.020, TOP, IVORY)], 1.20, .65, .045, n=7)
    k.ring([(.0, .858, IVORY), (0, .8585, IVORY)], 1.15, .60, .03)

    def marble(a, b, p):
        c = mix(ink("e6d8bf"), ink("fff4e0"), .5 + .5 * n3(p, 3.4, 12))
        c = mix(c, ink("cfc6b8"), .55 * max(0, n3(p, 1.9, 31)))
        # Use has yellowed the serving side a little.
        return mix(c, ink("e8c58f"), .22 * max(0, (p.z - .30) / .35) * (.5 + .5 * n3(p, 6.0, 20)))
    k.face((0, TOP, 0), X, Z * -1, 2.36, 1.26, 52, 28, IVORY, marble)
    veins(k)
    # Rounded corners of the slab's flat are covered by its own lip.
    k.ring([(.036, TOP + .0004, BRONZE), (.041, TOP + .0004, BRONZE)], 1.20, .65, .045, n=7)

    # Wear on the lacquer: knocks along the plinth, rubbed corners, drips.
    rnd = Random(5)
    for i in range(15):
        x = rnd.uniform(-1.10, 1.10)
        k.chip((x, rnd.choice((.030, .045, .078)) + rnd.uniform(-.008, .008), .6312), X, UP, rnd.uniform(.004, .010), rnd.choice((mix(DEEP, PRIMER, .45), JADE, mix(DEEP, BRONZE[:3] + (1, 0), .5))), i, 7)
    for i in range(16):
        x = rnd.choice((-1, 1)) * rnd.uniform(.36, 1.0)
        y = rnd.choice((.30, .315, .735, .745)) + rnd.uniform(-.006, .006)
        k.chip((x, y, front + .0016), X, UP, rnd.uniform(.003, .007), mix(JADE, PRIMER, rnd.uniform(.3, .8)), 60 + i, 6)
    for i, (x, col) in enumerate(((.12, JUICE[2]), (.36, JUICE[2]))):
        # A dried run of juice over the edge of the marble.
        z, long = .6515, (.040, .026)[i]
        k.tube([V((x, .912, z - .002)), V((x + .001, .900, z)), V((x, .900 - long * .55, z))], [.0035, .0030, .0042],
               mix(col, OAK, .25), 6)


def veins(k):
    """Fine grey-gold veins that wander over the slab, fork and fade out."""
    rnd = Random(31)
    for i in range(30):
        p = V((rnd.uniform(-1.15, 1.15), TOP + .0005, rnd.uniform(-.58, .58)))
        way = rnd.choice((.55, .62, .75, 2.4)) + rnd.uniform(-.15, .15)
        n = rnd.randrange(12, 34)
        grey = mix(ink("a29a90"), ink("c49a62"), rnd.random() * .6)
        left, cols = [], []
        for j in range(n):
            a = way + 1.5 * n3(p, 6.0, i) + rnd.uniform(-.22, .22)
            q = p + V((cos(a), 0, sin(a))) * .024
            if abs(q.x) > 1.155 or abs(q.z) > .605:
                break
            w = (.0009 + .0022 * abs(sin(j * .55 + i))) * sin(pi * (j + .6) / n)
            side = V((-sin(a), 0, cos(a)))
            left.append([p - side * w, p + side * w])
            cols.append(mix(ink("e6d8bf"), grey, .50 * sin(pi * (j + .6) / n)))
            p = q
        if len(left) < 5:
            continue
        start = k.mark()
        k.sheet([row[::-1] for row in left], grey, False)
        for j, c in enumerate(cols):
            k.over[start + j * 2] = k.over[start + j * 2 + 1] = c


def towel(k, at, n):
    """A folded linen towel over the bar, two green stripes near the hem."""
    u = V((0, 0, 1))
    wide, rows = .24, []
    drop = [(.012, -.300), (.013, -.20), (.015, -.10), (.012, -.02), (.009, .010), (0, .0135), (-.009, .010), (-.010, -.02), (-.009, -.10), (-.007, -.19)]
    for i, (out, y) in enumerate(drop):
        row = []
        for j in range(17):
            t = j / 16 - .5
            fold = .0075 * sin(t * 22 + y * 5) * min(1, abs(y) * 9)
            row.append(at + n * (out + fold * (1 if out >= 0 else -.4)) + UP * (y - .004 * cos(t * 9)) + u * wide * t * (1 + .05 * min(1, abs(y) * 5)))
        rows.append(row)
    fine = []
    for a, b in zip(rows, rows[1:]):
        for s in range(4):
            fine.append([p.lerp(q, s / 4) for p, q in zip(a, b)])
    fine.append(rows[-1])
    start = k.mark()
    k.sheet(fine, LINEN)
    for i in range(len(fine)):
        y = fine[i][8].y - at.y
        stripe = -.275 < y < -.258 or -.247 < y < -.238
        for j in range(17):
            c = mix(LINEN, ink("d8c49c"), .5 + .5 * n3(fine[i][j], 16.0, 2))
            k.over[start + i * 17 + j] = LACQUER if stripe and i < 8 else shade(c, .92 + .09 * sin(j * 1.35))


def tool(k, at, n, kind):
    """What hangs from the hooks: strainer, bar spoon, ladle, peeler."""
    u = V((0, 0, 1))
    if kind == 0:
        k.torus(at - UP * .010, .010, .003, STEEL, n, 12, 5)
        k.tube([at - UP * .020, at - UP * .150], [.0055, .0075], OAK, 7)
        k.turned(at - UP * .150, [(.009, 0, STEEL), (.009, .012, STEEL), (0, .012, STEEL)], 8, -UP)
        c = at - UP * .215
        k.torus(c, .050, .0042, STEEL, n, 22, 6)
        for i in range(-4, 5):
            o = i * .0105
            half_w = (.050 ** 2 - o * o) ** .5
            for a, b in ((u, UP), (UP, u)):
                k.tube([c + b * o - a * half_w, c + b * o - n * .018 * (1 - abs(i) / 5), c + b * o + a * half_w], .0011, STEEL, 3, caps=False)
    elif kind == 1:
        path = [at - UP * (.004 + .013 * i) for i in range(24)]
        k.tube(path, .0034, STEEL, 6, twist=.6)
        for i in range(0, 20):
            pass
        k.ellipsoid(at - UP * .325, (.0065, .028, .017), STEEL, 10, 6, (n, UP, u))
        k.ellipsoid(at - UP * .002, (.007,) * 3, JUICE[1], 8, 6)
    elif kind == 2:
        k.tube(bez(at, at + n * .012 - UP * .06, at - UP * .15, at - UP * .225, 9), [.0045] * 9, GOLD, 7)
        c = at - UP * .245 + n * .012
        k.lathe(c, [(0, -.030), (.022, -.026), (.036, -.012), (.041, .006), (.043, .008), (.038, .006), (.033, -.008), (.020, -.020), (0, -.024)],
                GOLD, 16, UP)
    else:
        k.torus(at - UP * .008, .008, .0028, STEEL, n, 10, 5)
        k.tube([at - UP * .016, at - UP * .06, at - UP * .115], [.008, .011, .008], OAK_DARK, 8)
        k.turned(at - UP * .115, [(.010, 0, GOLD), (.010, .010, GOLD), (0, .010, GOLD)], 8, -UP)
        for s in (-1, 1):
            k.tube(bez(at - UP * .125, at - UP * .14 + u * s * .024, at - UP * .16 + u * s * .024, at - UP * .185 + u * s * .020, 7), .0032, STEEL, 6)
        k.bar(at - UP * .183 - u * .021, at - UP * .183 + u * .021, .011, .003, STEEL, n)


def shelves(k, g):
    """Behind the counter: bottles, crates and stacked glasses."""
    # Two crates of oranges on the lower shelf.
    for cx in (-.60, .58):
        base = V((cx, .206, -.24))
        for s in (-1, 1):
            for j in range(3):
                k.block(base + V((0, .036 + .062 * j, s * .180)), (.62, .050, .014), shade(OAK_PALE, .86 + .07 * j), .004)
                k.block(base + V((s * .312, .036 + .062 * j, 0)), (.014, .050, .36), shade(OAK_PALE, .82 + .08 * j), .004)
            for t in (-1, 1):
                k.block(base + V((s * .298, .095, t * .166)), (.026, .19, .026), OAK, .004)
        k.block(base + UP * .008, (.61, .014, .35), OAK_DARK, .003)
        k.turned(base + V((0, .098, -.188)), [(.050, 0, IVORY), (.050, .002, IVORY), (0, .002, IVORY)], 20, -Z)
        badge(k, base + V((0, .098, -.191)), 2 if cx < 0 else 0, .036, -Z)
        rnd = Random(int(cx * 100))
        for i in range(7):
            for j in range(4):
                p = base + V((-.255 + .085 * i + .02 * (j % 2), .135 + .025 * rnd.random(), -.13 + .085 * j))
                axis = V((rnd.uniform(-1, 1), rnd.uniform(.2, 1), rnd.uniform(-1, 1)))
                if cx < 0:
                    orange(k, p, .044, axis, ORANGE, 10, 7, i)
                else:
                    lemon(k, p, .034, V((axis.x, .3, axis.z)), LIME, i, 8)
    # Syrup bottles, each with a paper label and a cork.
    y = .522
    hues = [ink("2c8f5e"), ink("c23a63"), ink("d9861f"), ink("58a9c9"), ink("7a3b2a"), ink("3b7d8c")]
    for i in range(6):
        x = -.93 + .145 * i
        hue = hues[i]
        tall = 1 + .12 * (i % 3)
        c = V((x, y, -.27 - .05 * (i % 2)))
        k.turned(c, [(.036, 0, shade(hue, .7)), (.042, .008, hue), (.042, .052 * tall, IVORY), (.0424, .054 * tall, IVORY), (.0424, .112 * tall, hue),
                     (.042, .114 * tall, hue), (.040, .140 * tall, mix(hue, FROST, .25)), (.018, .180 * tall, hue), (.015, .222 * tall, GOLD),
                     (.018, .224 * tall, GOLD), (.018, .236 * tall, OAK), (.012, .237 * tall, OAK_PALE), (.013, .262 * tall, OAK_PALE), (0, .262 * tall, OAK)], 16)
        badge(k, c + V((0, .083 * tall, -.0430)), (0, 1, 2, 3, 1, 0)[i], .020, -Z)
    # Glasses upside down in rows.
    for i in range(5):
        for j in range(2):
            tumbler(g, k, V((.17 + .105 * i, y, -.38 + .11 * j)), .040, .115, None, True)
    # A big bowl of raspberries and a jar of paper straws.
    c = V((.83, y, -.27))
    k.turned(c, [(.050, 0, IVORY), (.055, .008, IVORY), (.045, .018, IVORY), (.095, .060, LACQUER), (.118, .096, GOLD), (.121, .100, GOLD),
                 (.112, .098, IVORY), (.085, .062, IVORY), (0, .040, IVORY)], 26)
    rnd = Random(3)
    for i in range(17):
        a, r = i * 2.4, .020 * i ** .5
        raspberry(k, c + V((cos(a) * r, .094 + .030 * (1 - r / .09), sin(a) * r)), .019, (rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)), i)


def tumbler(g, k, at, r, h, juice=None, down=False, straw=None):
    """Glass goes in the transparent part, its contents in the painted one."""
    prof = [(0, .004), (r * .78, .004), (r * .82, .010), (r, h), (r * .95, h), (r * .76, .016), (0, .016)]
    if down:
        prof = [(a, h - b) for a, b in prof][::-1]
    g.lathe(at, prof, FROST, 14)
    if juice:
        top = h * .80
        rr = lambda y: r * (.76 + .19 * y / h) * .97
        k.turned(at, [(rr(.02), .018, shade(juice, .86)), (rr(top * .5), top * .5, juice), (rr(top), top, mix(juice, PITH, .5)), (0, top, mix(juice, PITH, .3))], 14)
    if straw:
        a = at + V((-r * .4, .02, 0))
        b = at + V((r * .85, h + .055, -r * .2))
        for i in range(8):
            k.tube([a.lerp(b, i / 8), a.lerp(b, (i + 1) / 8)], .0045, straw if i % 2 else IVORY, 6, caps=i == 7)


def press(k):
    y = TOP
    # Cast bed plate under the whole press, bolted through the marble.
    k.ring([(0, y, BRONZE), (0, y + .012, GOLD), (.006, y + .020, BRONZE), (.014, y + .021, BRONZE)], .455, .150, .06, n=6, cap=BRONZE)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.nut(V((sx * .418, y + .026, sz * .108)), UP, .013, .013, EDGE)
    # Two turned columns with fluted shafts and leaf capitals.
    for s in (-1, 1):
        c = V((s * .36, y, 0))
        k.turned(c, [(.080, .018, GOLD), (.082, .030, EDGE), (.076, .044, BRONZE), (.056, .052, GOLD), (.062, .066, GOLD), (.052, .080, JADE),
                     (.040, .110, JADE), (.038, .500, GOLD), (.052, .508, EDGE), (.055, .522, GOLD), (.052, .540, GOLD), (.040, .550, JADE),
                     (.037, .980, GOLD), (.048, .988, EDGE), (.042, 1.000, MALACHITE), (.044, 1.020, GOLD), (.068, 1.090, GOLD), (.078, 1.098, EDGE), (.078, 1.120, GOLD),
                     (0, 1.120, GOLD)], 20)
        for low, high in ((.125, .488), (.565, .968)):
            for i in range(8):
                a = tau * i / 8
                e = V((cos(a), 0, sin(a)))
                k.tube([c + e * .0375 + UP * low, c + e * .036 + UP * high], .0056, MALACHITE if i % 2 else GOLD, 5, caps=True)
        for i in range(8):
            a = tau * i / 8
            e = V((cos(a), 0, sin(a)))
            petal(k, c + e * .042 + UP * 1.008, (UP + e * .30).normalized(), e, .080, .017, GOLD, .022, 4)
    # Crown beam: a riveted casting with a dished centre and two enamel plates.
    k.block((0, 2.092, 0), (.98, .082, .150), JADE, .014)
    k.ring([(.012, 2.133, GOLD), (0, 2.140, EDGE), (0, 2.152, GOLD), (.018, 2.162, GOLD)], .515, .092, .03, cap=GOLD)
    k.ring([(.024, 2.030, BRONZE), (.006, 2.036, GOLD), (.006, 2.050, GOLD), (.018, 2.054, GOLD)], .505, .090, .03)
    k.turned((0, 2.02, 0), [(.066, -.012, BRONZE), (.080, 0, GOLD), (.098, .018, EDGE), (.100, .040, JADE), (.100, .112, GOLD), (.108, .124, EDGE),
                            (.100, .142, GOLD), (.074, .160, BRONZE), (.058, .166, INK), (0, .166, INK)], 28)
    for i in range(10):
        a = tau * i / 10
        k.screw(V((cos(a) * .086, 2.170, sin(a) * .086)), UP, .008)
    for s in (-1, 1):
        for face in (1, -1):
            p = V((s * .172 if face > 0 else s * .27, 2.090, face * .078))
            wide = .170 if face > 0 else .30
            k.block(p + Z * face * .020, (wide, .066, .046), GOLD, .008)
            k.block(p + Z * face * .042, (wide - .014, .052, .006), INK, .003)
        for x in (.285, .405, .452):
            k.screw((s * x, 2.092, .075), Z, .010)
        # Cast brackets: a strut, a scroll in the corner and a boss.
        k.tube(bez(V((s * .36, 1.80, 0)), V((s * .345, 1.95, 0)), V((s * .28, 2.015, 0)), V((s * .15, 2.030, 0)), 11), .0135, GOLD, 8)
        spiral = [V((s * (.306 + (.034 - .0015 * i) * cos(i * .55)), 1.972 + (.034 - .0015 * i) * sin(i * .55), 0)) for i in range(18)]
        k.tube(spiral, .0055, EDGE, 6)
        k.turned((s * .470, 2.160, 0), [(.030, 0, GOLD), (.022, .010, GOLD), (.040, .034, EDGE), (.043, .048, GOLD), (.026, .070, GOLD), (.012, .078, GOLD),
                                        (.016, .088, EDGE), (0, .106, GOLD)], 14)

    basket(k)
    # The spout: from the gutter, through a tap, over the glass.
    k.nut(V((0, y + .075, .322)), Z, .030, .022)
    path = bez(V((0, y + .075, .28)), V((0, y + .080, .42)), V((0, y + .22, .385)), V((0, y + .285, .41)), 9) \
        + bez(V((0, y + .312, .425)), V((0, y + .352, .455)), V((0, y + .350, .505)), V((0, y + .292, .505)), 7)
    k.tube(path, [.024] * 9 + [.022, .021, .020, .020, .020, .021, .022], GOLD, 12)
    k.torus((0, y + .294, .505), .021, .0055, EDGE, UP, 16, 6)
    c = V((0, y + .175, .400))
    k.ellipsoid(c, (.036, .034, .036), GOLD, 14, 9)
    k.turned(c, [(.016, .030, BRONZE), (.016, .046, GOLD), (.010, .052, GOLD), (.010, .066, GOLD), (0, .066, GOLD)], 10, X)
    k.bar(c + X * .060 - UP * .006, c + X * .060 + UP * .075, .013, .009, GOLD, X)
    k.ellipsoid(c + X * .060 + UP * .086, (.014, .017, .014), JUICE[2], 10, 7)
    # Drip tray: a slotted brass dish with a rim.
    k.turned((0, y, .505), [(.112, 0, BRONZE), (.116, .010, GOLD), (.116, .020, EDGE), (.108, .024, GOLD), (.102, .012, INK), (0, .012, INK)], 32)
    for i in range(-5, 6):
        o = i * .0165
        w = (.100 ** 2 - o * o) ** .5
        k.bar((-w, y + .0175, .505 + o), (w, y + .0175, .505 + o), .0075, .006, STEEL, UP)
    k.torus((0, y + .0195, .505), .040, .003, STEEL, UP, 22, 5)


def basket(k):
    y = TOP
    # A lipped gutter catches the juice.
    k.turned((0, y, 0), [(.285, .018, BRONZE), (.300, .024, GOLD), (.318, .040, GOLD), (.330, .070, EDGE), (.326, .076, GOLD), (.312, .058, BRONZE),
                         (.290, .046, JUICE[2]), (.20, .046, JUICE[2]), (0, .046, JUICE[2])], 40)
    k.turned((0, y + .046, .0), [(.262, 0, OAK_DARK), (.262, .022, OAK_DARK), (.240, .024, OAK_DARK), (0, .024, OAK_DARK)], 32)
    # Oak staves with daylight between them, each with its own grain.
    n = 22
    for i in range(n):
        a = tau * i / n
        e, s = V((cos(a), 0, sin(a))), V((-sin(a), 0, cos(a)))
        start = k.mark()
        rows = []
        for j in range(8):
            t = j / 7
            r = .246 + .020 * sin(pi * (.12 + .70 * t))
            h = y + .070 + .330 * t
            wide = .0295 * (1 - .10 * (j in (0, 7)))
            thick = .0095 * (1 - .4 * (j in (0, 7)))
            c = e * r + UP * h
            rows.append([c - s * wide - e * thick, c - s * wide + e * thick * .5, c - s * wide * .8 + e * thick, c + s * wide * .8 + e * thick,
                         c + s * wide + e * thick * .5, c + s * wide - e * thick])
        k.rings(rows, OAK, False, cap0=True, cap1=True)
        tone = .84 + .26 * ((i * 7) % 5) / 4
        k.tint(start, lambda p: shade(mix(wood(p, i), ink("5a3320"), .55 * max(0, 1 - (p.y - y - .07) / .10)), tone))
    # Three riveted hoops and the clasp that opens the basket.
    for h, r, w in ((.115, .2685, .026), (.245, .2785, .030), (.368, .2675, .026)):
        k.lathe((0, y + h, 0), [(r - .004, -w / 2), (r + .003, -w / 2 + .003), (r + .0045, 0), (r + .003, w / 2 - .003), (r - .004, w / 2)], GOLD, 44)
        for i in range(n):
            a = tau * i / n
            e = V((cos(a), 0, sin(a)))
            k.turned(e * (r + .0035) + UP * (y + h), [(.0062, 0, EDGE), (.0045, .0032, EDGE), (0, .0042, EDGE)], 7, e)
        a = pi * .30
        e, s = V((cos(a), 0, sin(a))), V((-sin(a), 0, cos(a)))
        c = e * (r + .010) + UP * (y + h)
        k.block(c, (.050, w + .010, .016), BRONZE, .004, (s, UP, e))
        k.tube([c - UP * .024 + e * .010, c + UP * .024 + e * .010], .0065, EDGE, 8)
    # The heap. Under it dark pulp, so that no gap shows the marble.
    k.turned((0, y, 0), [(.236, .345, shade(ORANGE, .45)), (.10, .372, shade(BERRY, .5)), (0, .376, shade(BERRY, .5))], 20)
    rnd = Random(21)
    up = y + .394

    def lean(x, z, t=.8):
        return V((x * 3 * t + rnd.uniform(-.3, .3), 1, z * 3 * t + rnd.uniform(-.3, .3)))
    orange(k, (-.115, up - .004, .085), .062, lean(-.1, -.15), ORANGE, 20, 13, 1, True)
    orange(k, (.120, up - .010, -.095), .060, lean(.1, .1), ORANGE, 20, 13, 2)
    orange(k, (-.075, up - .012, -.140), .058, lean(-.2, .1), ORANGE, 18, 12, 3)
    half(k, (.100, up + .006, .118), .060, (.25, .80, .62), ORANGE)
    half(k, (-.010, up + .012, -.030), .058, (-.25, .90, .30), ORANGE)
    lemon(k, (.180, up - .010, .030), .040, (.35, .15, 1), LEMON, 5)
    half(k, (-.180, up - .004, -.030), .044, (-.55, .75, .35), LIME)
    lemon(k, (.020, up - .010, -.190), .036, (1, .1, .2), LIME, 7)
    lemon(k, (-.030, up - .012, .190), .035, (1, .15, -.25), LIME, 9)
    for i, (x, z, r, ax) in enumerate(((.035, .070, .030, (-.4, .9, -.5)), (-.045, .150, .027, (.3, .6, -.8)), (.052, .172, .028, (-.6, .7, -.4)),
                                       (.205, -.060, .026, (-.7, .6, .2)), (-.165, .155, .024, (.6, .7, -.5)), (-.150, -.105, .026, (.5, .8, .4)))):
        strawberry(k, (x, up + .018, z), r, ax, i)
    for i, (x, z) in enumerate(((.085, .015), (.062, -.058), (-.105, .010), (-.080, -.066), (.150, .095), (.160, -.165), (-.200, .070))):
        raspberry(k, (x, up + .022, z), .019, (rnd.uniform(-1, 1), rnd.uniform(-1, .5), rnd.uniform(-1, 1)), i)
    for i, (x, z) in enumerate(((.030, .020), (-.050, .045), (.190, .095), (-.115, -.175), (.075, -.165))):
        ice_cube(k, V((x, up + .008, z)), .036, i)
    rose(k, (-.185, up + .010, .085), .040, (-.45, .85, .35))
    rose(k, (.120, up + .026, .042), .032, (.2, .95, .2))
    mint(k, V((.010, up + .008, .120)), (.8, .1, .9), .085)
    mint(k, V((-.10, up + .012, -.02)), (-1, .1, .15), .075)
    mint(k, V((.08, up + .010, -.12)), (.5, .1, -1), .075)


def jars(k, g):
    y = TOP
    for i, x in enumerate(JARS):
        s = 1 if x > 0 else -1
        c = V((x, y, -.02))
        # Seat: three ball feet, a stepped foot, an enamel ring in the colour of the juice.
        for q in range(3):
            a = tau * q / 3 + pi / 2
            k.ellipsoid(c + V((cos(a) * .118, .012, sin(a) * .118)), (.018, .013, .018), BRONZE, 10, 6)
        k.turned(c, [(.120, .012, BRONZE), (.146, .014, GOLD), (.152, .022, EDGE), (.152, .030, shade(JUICE[i], .82)), (.150, .040, EDGE),
                     (.143, .046, GOLD), (.140, .052, GOLD), (.130, .054, INK), (.112, .050, INK), (0, .050, INK)], 32)
        # Lid: gasket, knurled ring, dome and the union to the pipe.
        k.turned(c, [(.120, .655, INK), (.132, .657, BRONZE), (.142, .664, GOLD), (.144, .690, EDGE), (.136, .700, GOLD), (.112, .716, GOLD),
                     (.072, .738, GOLD), (.040, .746, GOLD), (.036, .752, BRONZE), (.036, .772, BRONZE), (0, .772, BRONZE)], 32)
        for q in range(32):
            a = tau * q / 32
            e = V((cos(a), 0, sin(a)))
            k.tube([c + e * .1435 + UP * .668, c + e * .1445 + UP * .688], .0042, GOLD if q % 2 else EDGE, 4, caps=False)
        k.nut(c + UP * .782, UP, .030, .026)
        # Tie rods with acorn nuts, clear of the tap.
        for q in range(4):
            a = tau * q / 4 + pi / 4
            e = V((cos(a), 0, sin(a)))
            k.tube([c + e * .1385 + UP * .046, c + e * .1385 + UP * .704], .0062, GOLD, 7, caps=False)
            for h in (.056, .652):
                k.nut(c + e * .1385 + UP * h, UP, .0115, .012, EDGE)
            k.turned(c + e * .1385 + UP * .700, [(.011, 0, EDGE), (.011, .010, GOLD), (.008, .018, GOLD), (0, .024, GOLD)], 8)
        # Level marks on a slim strip up the side.
        e = V((s * sin(.95), 0, cos(.95)))
        u = UP.cross(e)
        k.bar(c + e * .1290 + UP * .070, c + e * .1290 + UP * .640, .014, .003, IVORY, e)
        for q in range(11):
            k.bar(c + e * .1310 + UP * (.080 + .054 * q) - u * .006, c + e * .1310 + UP * (.080 + .054 * q) + u * (.006 if q % 5 == 0 else .000), .0032, .002, INK, e)
        # The tap: flange, body, porcelain lever and a drip cup.
        t = c + V((0, .094, .124))
        k.turned(t, [(.026, 0, GOLD), (.026, .008, EDGE), (.013, .012, GOLD), (.013, .050, GOLD), (.019, .054, GOLD), (.019, .082, EDGE), (.011, .090, GOLD), (0, .092, GOLD)], 14, Z)
        k.tube([t + Z * .068, t + Z * .070 - UP * .030], [.0105, .0085], GOLD, 10)
        k.torus(t + Z * .070 - UP * .031, .0085, .003, EDGE, UP, 12, 5)
        k.turned(t + Z * .068, [(.009, .012, GOLD), (.007, .030, GOLD), (.011, .034, EDGE), (.0085, .042, IVORY), (.014, .068, IVORY), (.013, .080, JUICE[i]),
                                (.009, .088, JUICE[i]), (0, .090, JUICE[i])], 12)
        k.turned(V((x, y, t.z + .070)), [(.036, 0, BRONZE), (.040, .010, GOLD), (.040, .014, EDGE), (.035, .008, INK), (0, .007, INK)], 20)
        k.ellipsoid(V((x, y + .008, t.z + .070)), (.020, .003, .018), JUICE[i], 12, 5)
        # The swan neck carries the sap to a valve on the column and on to the basket.
        far = abs(x) > .7
        back = -.23 - .065 * far
        col = V((s * .36, 0, 0))
        knee = V((s * (.402 if far else .340), y + .80, back + .03))
        first = [c + UP * .79] + bez(c + UP * .81, c + V((0, .97, -.02)), V((x - s * .02, y + .985, back)), V((x - s * (.24 if far else .12), y + .93, back)), 10)
        second = bez(first[-1], first[-1] + V((-s * .08, -.02, 0)), knee + UP * .10, knee, 8)[1:]
        low = V((s * (.250 if far else .150), y + .520, -.215 if far else -.255))
        third = bez(knee, knee - UP * .16, low + V((s * .10, .05, -.05)), low, 10)[1:]
        lip = V((s * (.225 if far else .110), y + .472, -.130 if far else -.222))
        tone = mix(BRONZE, JUICE[i], .34)
        path = first + second + third + bez(low, low + V((-s * .02, -.005, .02)), lip + UP * .03, lip, 5)[1:]
        k.tube(path, .0145, tone, 10)
        k.torus(lip, .0145, .004, EDGE, UP, 12, 5)
        for p, q in ((first[-1], first[-1] - first[-2]), (knee, V((0, -1, 0)))):
            k.nut(p, q, .0245, .022)
        # A little wheel valve in the colour of its juice.
        hub = knee - UP * .075 + V((0, 0, -.004))
        k.ellipsoid(hub, (.022, .024, .022), GOLD, 12, 8)
        k.turned(hub, [(.007, .014, GOLD), (.007, .044, GOLD), (.013, .046, EDGE), (0, .054, EDGE)], 8, -Z)
        k.torus(hub - Z * .046, .027, .0052, JUICE[i], Z, 18, 6)
        for q in range(4):
            a = tau * q / 4 + .4
            k.tube([hub - Z * .046, hub - Z * .046 + V((cos(a) * .026, sin(a) * .026, 0))], .0034, GOLD, 5, caps=False)
        # Clip to the column.
        k.bar(V((col.x, knee.y - .02, -.036)), V((knee.x, knee.y - .02, knee.z + .008)), .012, .012, GOLD, UP)
        # The glass itself.
        g.lathe(c, [(.121, .052), (.126, .066), (.126, .632), (.121, .654)], FROST, 30)


def counter_top(k, g):
    """What the last shift left standing."""
    y = TOP
    rnd = Random(8)
    # Right: a board with a halved orange, slices, a peel and the knife.
    c = V((.80, y, .425))
    tilt = -.16
    u, w = V((cos(tilt), 0, sin(tilt))), V((-sin(tilt), 0, cos(tilt)))
    start = k.mark()
    k.block(c + UP * .011, (.40, .022, .215), OAK, .006, (u, UP, w))
    k.tint(start, lambda p: wood(V((p.x, p.z * 3, 0)), 4))
    for j in range(5):
        start = k.mark()
        z = -.086 + .043 * j
        k.face(c + UP * .0225 + w * z, u, -w, .385, .041, 16, 2, OAK, lambda a, b, p, j=j: wood(V((p.z * 2.4 + j, p.x * 2.4, j * 1.7)), j, shade(OAK_PALE, .92)))
    k.torus(c + u * -.180 + UP * .0225, .010, .003, OAK_DARK, UP, 12, 4)
    half(k, c + u * -.080 + w * -.030 + UP * .062, .042, (.10, 1, .25), ORANGE)
    half(k, c + u * .010 + w * -.050 + UP * .050, .041, (-.55, .55, .75), ORANGE)
    for j in range(3):
        slab = c + u * (.085 + .030 * j) + w * (-.030 + .010 * j) + UP * (.0275 + .0055 * j)
        k.turned(slab, [(.038, -.003, ORANGE), (.038, .002, ORANGE), (0, .002, PITH)], 22)
        slice_face(k, slab + UP * .003, .038, (.02 * j, 1, .03), ORANGE)
    # Knife: ground blade, bolster, riveted scales.
    a, b = c + u * -.150 + w * .062 + UP * .027, c + u * .035 + w * .068 + UP * .027
    d = (b - a).normalized()
    side = d.cross(UP)
    k.poly([a - side * .012, a + side * .012, b + side * .001, b - d * .03 - side * .012, a + UP * .0025, b - d * .02 + UP * .0025],
           [(0, 1, 2, 3), (0, 3, 5, 4), (4, 5, 2, 1)], STEEL, False)
    k.block(b * 0 + a - d * .006 + UP * .002, (.012, .013, .026), GOLD, .003, (d, UP, side))
    k.block(a - d * .062 + UP * .002, (.100, .014, .022), OAK_DARK, .005, (d, UP, side))
    for j in range(3):
        k.turned(a - d * (.030 + .032 * j) + UP * .009, [(.0032, 0, EDGE), (0, .001, EDGE)], 7)
    # A curl of peel hangs over the edge of the board.
    curl = []
    for i in range(26):
        t = i / 25
        q = c + u * (.150 + .024 * cos(t * 9)) + w * (.070 + .024 * sin(t * 9) + .02 * t) + UP * (.026 + .030 * abs(sin(t * 5)) * (1 - t))
        curl.append([q - UP * .006 + u * .004, q + UP * .006])
    k.sheet(curl, ORANGE)

    # Left: a brass tray with three poured glasses.
    c = V((-.80, y, .435))
    k.ring([(.010, 0, BRONZE), (0, .006, GOLD), (0, .016, EDGE), (.006, .018, GOLD), (.012, .008, GOLD)], .205, .100, .06, c, 7, GOLD)
    for i, (dx, dz, hue) in enumerate(((-.125, .010, 0), (0, -.022, 1), (.122, .012, 2))):
        at = c + V((dx, .008, dz))
        tumbler(g, k, at, .036, .118, JUICE[hue], False, (GREENS[1], JUICE[1], LACQUER)[i])
        rim = at + V((.034, .116, .006))
        if hue == 2:
            k.turned(rim, [(.024, -.002, ORANGE), (.024, .002, ORANGE), (0, .002, PITH)], 18, Z)
            slice_face(k, rim + Z * .0025, .024, Z, ORANGE, 8)
        elif hue == 1:
            strawberry(k, rim + UP * .006, .015, (.1, 1, .2), 5)
        else:
            mint(k, at + V((-.004, .094, .004)), (.4, .9, .5), .045)
    # Reamer with a wrung-out half beside it.
    c = V((.355, y, .420))
    k.turned(c, [(.050, 0, IVORY), (.062, .006, IVORY), (.066, .020, GOLD), (.0665, .024, GOLD), (.060, .022, IVORY), (.054, .012, mix(ORANGE, PITH, .3)), (.030, .012, IVORY)], 26)
    for i in range(10):
        a = tau * i / 10
        e, s = V((cos(a), 0, sin(a))), V((-sin(a), 0, cos(a)))
        p = c + UP * .012
        k.poly([p + e * .034, p + e * .027 + s * .0085, p + UP * .046, p + e * .027 - s * .0085, p + e * .026 + UP * .022],
               [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], IVORY)
    k.torus(c + V((.076, .014, 0)), .014, .0045, IVORY, UP, 14, 6)
    # Call bell.
    c = V((-.335, y, .455))
    k.turned(c, [(.046, 0, INK), (.048, .008, INK), (.044, .012, GOLD), (.043, .016, EDGE), (.039, .034, GOLD), (.024, .049, GOLD), (.006, .054, GOLD),
                 (.006, .062, BRONZE), (.011, .064, EDGE), (.009, .070, EDGE), (0, .072, EDGE)], 24)
    # Menu card in a brass foot, on the back edge, facing the guest who orders there.
    c = V((.02, y, -.475))
    k.block(c + UP * .010, (.120, .020, .045), GOLD, .006)
    k.block(c + V((0, .100, 0)), (.150, .170, .007), IVORY, .002)
    k.frame(c + V((0, .100, -.0035)), X, UP, -Z, .150, .170, .008, .003, GOLD)
    for j in range(4):
        badge(k, c + V((.045, .152 - .034 * j, -.006)), j, .013, -Z)
        k.block(c + V((-.016, .152 - .034 * j, -.0040)), (.070, .005, .001), INK, .0004)
    # Napkins under a pebble, near the cylinders on the far side.
    c = V((-.78, y, -.45))
    for j in range(6):
        a = .10 * sin(j * 2.1)
        k.block(c + UP * (.003 + .005 * j), (.130, .0045, .130), shade(LINEN, .94 + .012 * j), .001, (V((cos(a), 0, sin(a))), UP, V((-sin(a), 0, cos(a)))))
    k.ellipsoid(c + UP * .042, (.032, .014, .026), ink("6f8a92"), 14, 8)
    # Straws in a ribbed jar.
    c = V((.78, y, -.45))
    k.turned(c, [(.040, 0, IVORY), (.046, .006, IVORY), (.046, .040, LACQUER), (.0465, .042, LACQUER), (.0465, .062, IVORY), (.046, .064, IVORY),
                 (.047, .096, GOLD), (.049, .100, GOLD), (.043, .100, INK), (0, .080, INK)], 22)
    for j in range(11):
        a, r = j * 2.4, .010 * j ** .5
        e = V((cos(a), 0, sin(a)))
        p, q = c + e * r + UP * .080, c + e * (r + .024) + UP * (.185 + .012 * (j % 3))
        for i in range(6):
            k.tube([p.lerp(q, i / 6), p.lerp(q, (i + 1) / 6)], .0042, (JUICE[j % 3] if i % 2 else IVORY), 5, caps=i == 5)
    # Rings and drops where glasses stood.
    for x, z, r, hue in ((-.50, .52, .034, 1), (.19, .53, .036, 2), (.215, .50, .034, 2), (.53, .555, .030, 0)):
        k.lathe((x, y + .0008, z), [(r, 0), (r + .0035, 0)], mix(ink("e9dcc4"), JUICE[hue], .22), 26)
    for i in range(18):
        hue = JUICE[rnd.randrange(3)]
        r = rnd.uniform(.003, .0085)
        x, z = rnd.uniform(-.58, .60), rnd.uniform(.33, .60)
        if abs(x) < .14 and z > .38:
            z = .625
        k.ellipsoid((x, y, z), (r, .0016, r * rnd.uniform(.7, 1.1)), hue, 9, 4)
    # Two oranges and a strawberry rolled clear of the basket.
    orange(k, (.545, y + .048, .335), .050, (.5, .8, .4), ORANGE, 20, 13, 11, True)
    lemon(k, (.468, y + .032, .300), .032, (.8, .05, .6), LEMON, 12)
    strawberry(k, (-.500, y + .022, .375), .024, (.9, .25, .5), 13)
    strawberry(k, (-.555, y + .021, .345), .023, (-.3, .2, 1), 14)


def wheel():
    k = Bar()
    # Rim: a brass core with turned oak grips let in between ferrules.
    k.torus((0, 0, 0), .392, .017, GOLD, UP, 56, 8)
    for i in range(8):
        a0, a1 = tau * (i + .13) / 8, tau * (i + .87) / 8
        path = [V((cos(a0 + (a1 - a0) * j / 8) * .392, 0, sin(a0 + (a1 - a0) * j / 8) * .392)) for j in range(9)]
        start = k.mark()
        k.tube(path, [.019, .023, .0255, .0265, .027, .0265, .0255, .023, .019], OAK, 9)
        k.tint(start, lambda p: mix(wood(V((p.x * 1.6, p.z * 6, p.y)), i), OAK_PALE, .35 * max(0, p.y / .027)))
        for p, q in ((path[0], path[1]), (path[-1], path[-2])):
            k.turned(p, [(.0215, -.007, EDGE), (.0225, 0, GOLD), (.0215, .007, GOLD), (0, .007, GOLD)], 12, q - p)
    k.torus((0, .002, 0), .335, .0065, EDGE, UP, 44, 6)
    # Hub with a star of eight points, and curved spokes.
    k.turned((0, -.05, 0), [(.070, 0, GOLD), (.084, .016, EDGE), (.088, .040, GOLD), (.084, .072, GOLD), (.062, .088, BRONZE), (.048, .098, JADE), (.052, .120, JADE),
                            (.060, .140, GOLD), (.056, .154, MALACHITE), (.040, .182, GOLD), (.020, .200, GOLD), (.024, .214, EDGE), (.016, .232, GOLD), (0, .240, GOLD)], 24)
    for i in range(8):
        a = tau * i / 8
        e, s = V((cos(a), 0, sin(a))), V((-sin(a), 0, cos(a)))
        k.tube(bez(e * .070, e * .16 + s * .055 + UP * .020, e * .27 - s * .040 + UP * .016, e * .378, 11),
               [.018, .0155, .013, .0115, .0105, .010, .0105, .011, .0125, .0145, .016], GOLD if i % 2 else MALACHITE, 9, caps=False)
        k.ellipsoid(e * .222 + s * .005 + UP * .014, (.0165, .0135, .0165), EDGE, 10, 7)
        petal(k, e * .050 + UP * .046, e, UP, .044, .013, EDGE, .002, 4)
    # One tall crank knob.
    p = V((.392, 0, 0))
    k.turned(p, [(.012, .020, GOLD), (.016, .034, EDGE), (.010, .044, GOLD), (.012, .056, OAK), (.022, .084, OAK), (.024, .116, OAK), (.016, .146, GOLD),
                 (.010, .150, GOLD), (0, .158, GOLD)], 14)
    return k.build("PressWheel", sharp=40)


def head():
    k = Bar()
    # The origin is the underside of the plate: an oak platen under a ribbed casting.
    start = k.mark()
    k.turned((0, 0, 0), [(0, 0, OAK), (.186, 0, OAK), (.196, .006, OAK), (.198, .026, OAK), (.190, .030, OAK)], 32)
    k.tint(start, lambda p: mix(wood(V((p.x, p.z * 4, p.y)), 6), ink("a0441f"), .45 * max(0, 1 - p.y / .012)))
    k.turned((0, 0, 0), [(.190, .028, BRONZE), (.204, .031, GOLD), (.204, .046, EDGE), (.194, .052, GOLD), (.110, .062, GOLD), (.090, .082, BRONZE),
                         (.072, .110, GOLD), (.076, .122, EDGE), (.056, .136, GOLD), (.030, .140, STEEL), (.030, .955, STEEL), (0, .955, STEEL)], 32)
    for i in range(8):
        a = tau * i / 8
        e, s = V((cos(a), 0, sin(a))), V((-sin(a), 0, cos(a))) * .007
        pts = [e * .186 + UP * .050, e * .066 + UP * .050, e * .066 + UP * .108, e * .110 + UP * .084, e * .182 + UP * .062]
        k.poly([p - s for p in pts] + [p + s for p in pts], [(4, 3, 2, 1, 0), (5, 6, 7, 8, 9), (4, 9, 8, 3), (3, 8, 7, 2)], GOLD, False, False)
        k.screw(V((cos(a + pi / 8) * .160, .054, sin(a + pi / 8) * .160)), UP, .010)
    # A square-cut thread: flank, crest and flank, wound as one strip.
    turns, n = 17, 18
    pitch = .78 / turns
    grid = []
    for i in range(turns * n + 1):
        a = tau * i / n
        e = V((cos(a), 0, sin(a)))
        h = .150 + pitch * i / n
        grid.append([e * .030 + UP * h, e * .0435 + UP * (h + pitch * .14), e * .0435 + UP * (h + pitch * .40), e * .030 + UP * (h + pitch * .54)])
    start = k.mark()
    k.sheet(grid, STEEL, False)
    for i in range(len(grid)):
        for j, c in enumerate((shade(BRONZE, .75), GOLD, EDGE, shade(BRONZE, .75))):
            k.over[start + i * 4 + j] = c
    return k.build("PressHead", sharp=40)


def main():
    k, g = Bar(), Bar()
    counter(k)
    press(k)
    jars(k, g)
    counter_top(k, g)
    shelves(k, g)
    body, glass = k.build("PressBody", sharp=40), g.build("PressGlass", sharp=0)
    ship("winter_juice_press", [body, glass, wheel(), head()], {
        "PressBody": ((-1.201, 0, -.651), (1.201, 2.27, .656), 112000), "PressGlass": ((-1.1, .5, -.5), (1.1, 1.6, .5), 5000),
        "PressWheel": ((-.45, -.06, -.45), (.45, .21, .45), 9000), "PressHead": ((-.21, 0, -.21), (.21, .96, .21), 6000)})


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    main()
