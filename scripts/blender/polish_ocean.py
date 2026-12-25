"""Ocean Terminal scenery: cottages, coastal plants, shore rocks, luggage, moorings.

    blender -b --factory-startup -noaudio --python-exit-code 1 \
        -P scripts/blender/polish_ocean.py [-- luggage rocks ...]

Every mesh is baked into the hall's own sections by fittings.gd cast(), so it
costs no extra draw. Dyes are "rrggbbaa" for enamel.gdshader: ff matte, aa
polished, 30 lit. A dye made by shell() (f0) takes the colour the caller passes.
In the rocks, aa marks turf for shore_rock.gdshader.
"""
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
import random
import sys

import numpy as np
from mathutils import Vector, noise

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from finish_kit import (FRONT, UP, X, Y, Z, Kit, circle, dye, grow, looking, mix, rounded,  # noqa: E402
                        shade, turn_x, turn_y, turn_z, unit, write)

OUT = Path(__file__).resolve().parents[2] / "assets/props/rebuild"
NAVY, BLUE, TEAL, RED = dye("153d61ff"), dye("21649bff"), dye("118784ff"), dye("cf3833ff")
INK, IRON, OAK, CORD = dye("10263dff"), dye("304861ff"), dye("955032ff"), dye("eab778ff")
WHITE, IVORY, SAND = dye("fff9e9ff"), dye("ffebc9ff"), dye("dfbe95ff")
GOLD, BRASS, EDGE = dye("edaa46aa"), dye("b66b2faa"), dye("ffda86aa")
LAMP, HOT, WARM = dye("ffebaf30"), dye("fff6d830"), dye("ffbf6430")
TILE, LEATHER = dye("d0522bff"), dye("6b3322ff")
SLATE, PINE, MOSS = dye("66798aff"), dye("297157ff"), dye("779a43ff")
SIDES = (-1, 1)


def shell(k=.8):
    """The caller's colour, times k / 0.8."""
    return np.array((k, k, k, .941))


def smooth(a, b, x):
    t = min(max((x-a) / (b-a), 0), 1)
    return t*t*(3-2*t)


def rough(p, seed=0.0):
    return noise.noise(Vector((p[0]+seed*3.1, p[1]-seed*1.7, p[2]+seed*2.3)))


def card(kit, points, normal, paints):
    """One leaf or petal. It is lit like the surface it grows on."""
    n = kit.axes @ unit(normal)
    for i, p in enumerate(points):
        kit.position.append(kit.axes @ np.asarray(p, float) + kit.at)
        kit.normal.append(n)
        kit.colour.append(paints[i] if isinstance(paints, list) else paints)
    kit.sizes.append(len(points))


def brick(kit, at, size, paint, axes=UP):
    """A plain block for slats and other parts too thin to need a bevel."""
    kit.slab(at, [(-size[0]/2, -size[1]/2), (size[0]/2, -size[1]/2), (size[0]/2, size[1]/2), (-size[0]/2, size[1]/2)],
             size[2], paint, 0, axes[:, 0], axes[:, 1])


def plate(kit, at, w, h, paint, proud=.012, bevel=.006, n=Z):
    """A bevelled plate on a surface that faces n, without its hidden back."""
    at, u = np.asarray(at, float), np.cross(Y, n)
    back = [at + u*x*w/2 + Y*y*h/2 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    front = [at + n*proud + u*x*(w/2-bevel) + Y*y*(h/2-bevel) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    kit.part(back + front, [(4, 5, 6, 7)] + [(i, (i+1) % 4, 4+(i+1) % 4, 4+i) for i in range(4)], paint, 30, sheet=True)


# ------------------------------------------------------------------ moorings

def rope_ring(kit, at, radius, wire, n, m, axes=UP):
    """A laid rope: the strands show as a slanted change of tone."""
    path = [np.asarray(at, float) + axes @ np.array((radius*cos(tau*i/n), 0, radius*sin(tau*i/n))) for i in range(n)]
    kit.tube(path, wire, lambda j, i: shade(CORD, 1.08 if (j+i) % 2 else .80), m, True)


def lantern(kit, at=(0, 0, 0), size=1.0, low=False):
    at = np.asarray(at, float)
    n = 8 if low else 14

    def turned(profile, paint, count=n):
        kit.lathe(at, [(r*size, h*size) for r, h in profile], paint, count)

    if low:
        turned([(0, 0), (.15, 0), (.17, .09), (0, .09)], BRASS)
        turned([(.112, .09), (.155, .375)], LAMP)
        turned([(.215, .375), (.20, .40), (.068, .50), (0, .50)], INK)
        turned([(0, .368), (.219, .37), (.219, .394), (.19, .394)], GOLD)
        kit.ball(at + Y*size*.52, .052*size, GOLD, 6, 4)
        return
    turned([(.150, 0), (.158, .012), (.156, .028), (.138, .040)], BRASS)
    turned([(.138, .040), (.166, .070), (.170, .084), (.108, .094)], GOLD)
    glass = [(.110, .092), (.132, .175), (.146, .260), (.152, .372)]
    warmth = [WARM, mix(WARM, HOT, .85), HOT, mix(WARM, HOT, .35)]
    kit.loft([[at + size*np.array((q*cos(tau*i/12), h, q*sin(tau*i/12))) for i in range(12)] for q, h in glass],
             lambda j, i: warmth[j], caps=False)
    turned([(.150, .364), (.212, .368), (.219, .382), (.206, .396)], GOLD)
    turned([(.206, .394), (.180, .415), (.110, .452), (.076, .505)], INK)
    turned([(.076, .500), (.090, .510), (.040, .534), (0, .540)], GOLD, 10)
    kit.ball(at + Y*size*.556, .030*size, EDGE, 8, 5)
    for i in range(6):
        d = turn_y(i*pi/3 + .3) @ X
        path = [at + size*(d*(q+.009) + Y*h) for q, h in glass]
        kit.tube(path, .0105*size, BRASS, 4, caps=False)
    kit.ring(at + Y*size*.232, .151*size, .0085*size, GOLD, 14, 4)


def bollard(low=False):
    kit = Kit()
    n = 10 if low else 16
    tones = [.60, .70, .82, .84, .76]
    heights = [(.151, -1.92), (.151, .10), (.148, .45), (.146, .80), (.146, .95)]
    kit.loft([[np.array((q*cos(tau*i/n), h, q*sin(tau*i/n))) for i in range(n)] for q, h in heights],
             lambda j, i: shell(tones[j]), caps=False)
    if low:
        kit.lathe((0, .774, 0), [(.146, 0), (.169, .01), (.169, .074), (.146, .084)], CORD, n)
        kit.lathe((0, 0, 0), [(.146, .95), (.174, .955), (.174, 1.0), (.15, 1.014), (0, 1.016)], GOLD, n)
        return kit
    kit.lathe((0, 0, 0), [(.186, .108), (.188, .134), (.176, .146), (.150, .150)], BRASS, n)
    for y in (.772, .806, .840):
        rope_ring(kit, (0, y, 0), .153, .0185, 16, 4)
    kit.lathe((0, 0, 0), [(.146, .938), (.176, .955), (.176, .986), (.162, 1.004), (.100, 1.014), (0, 1.016)],
              [BRASS, GOLD, EDGE, GOLD, GOLD], 24)
    return kit


def life_ring():
    """Unit major radius, in the XY plane."""
    kit = Kit()
    n, m = 32, 7
    rows, paint = [], []
    for i in range(n):
        a = tau*i/n
        out = X*cos(a) + Y*sin(a)
        rows.append([out*(1+.24*cos(tau*j/m)) + Z*.21*sin(tau*j/m) for j in range(m)])
        paint.append(RED if (i//4) % 2 == 0 else WHITE)
    kit.loft(rows, paint, loop=True, angle=70)
    for i in range(4):
        a = pi/4 + i*pi/2 + pi/8
        out = X*cos(a) + Y*sin(a)
        kit.ring(out, .262, .034, CORD, 8, 3, np.column_stack([out, np.cross(Z, out), Z]), squash=.90)
    path = []
    for i in range(24):
        a = pi/4 + pi/8 + tau*i/24
        r = 1.27 + .13*abs(sin(2*(a - pi/4 - pi/8)))
        path.append((X*cos(a) + Y*sin(a))*r)
    kit.tube(path, .036, lambda j, i: shade(CORD, 1.06 if j % 2 else .86), 4, True)
    return kit


def moorings():
    lamp, lamp_low = Kit(), Kit()
    lantern(lamp)
    lantern(lamp_low, low=True)
    write(OUT / "ocean_moorings.glb", {"Lantern": lamp, "LanternLow": lamp_low, "Bollard": bollard(),
                                       "BollardLow": bollard(True), "LifeRing": life_ring()})


# ------------------------------------------------------------------- luggage

def belt(kit, x, height, depth, width, paint, lift=.006, y0=0.0, r=.03, steps=2):
    """A strap round the case in the YZ plane."""
    path = rounded(depth + 2*lift, height + 2*lift, r, steps)
    rows = []
    for dx, inset in ((-width/2, .006), (-width/2, 0), (width/2, 0), (width/2, .006)):
        rows.append([np.array((x+dx, y0 + height/2 + y, z)) for z, y in (grow(path, -inset) if inset else path)])
    kit.loft(rows, paint, caps=False)


def buckle(kit, x, y, z, s=1.0):
    plate(kit, (x, y, z-.006), .070*s, .060*s, GOLD)
    plate(kit, (x, y, z+.006), .040*s, .030*s, LEATHER, .003, .002)
    plate(kit, (x, y+.004*s, z+.008), .010*s, .046*s, EDGE, .004, .002)


def handle(kit, x, y, z, w, h, r, paint):
    path = [(x-w, y-.006, z), (x-w, y+h*.55, z), (x-w*.62, y+h, z), (x+w*.62, y+h, z), (x+w, y+h*.55, z), (x+w, y-.006, z)]
    kit.tube(path, [r*.8, r*.9, r*1.2, r*1.2, r*.9, r*.8], paint, 6, caps=False)
    for s in SIDES:
        kit.box((x+s*w, y+.006, z), (.040, .014, .034), GOLD, .004)


def label_tag(kit, at, tilt):
    kit.slab(at, [(-.034, -.052), (.034, -.052), (.034, .036), (.018, .052), (-.018, .052), (-.034, .036)], .006,
             IVORY, 0, turn_z(tilt) @ X, turn_z(tilt) @ Y)
    c = np.asarray(at, float) + Z*.0036
    kit.flat(c - turn_z(tilt) @ Y*.012, circle(.020, 8), NAVY)
    kit.flat(c + turn_z(tilt) @ Y*.036, circle(.006, 4), LEATHER)


def suitcase(low=False):
    kit = Kit()
    w, h, d = .664, .424, .336
    steps = 1 if low else 3
    path = rounded(w, h, .066, steps)

    def row(inset, z):
        return [np.array((x, h/2 + .006 + y, z)) for x, y in (grow(path, -inset) if inset else path)]
    if low:
        kit.loft([row(.012, -d/2), row(0, -d/2+.016), row(0, d/2-.016), row(.012, d/2)], shell())
    else:
        kit.loft([row(.022, -d/2), row(0, -d/2+.022), row(0, d/2-.022), row(.007, d/2-.006), row(.022, d/2)],
                 [shell(.76), shell(.8), shell(.84), shell(.90)], angle=60)
        # The rim where the two halves meet, and a stitched panel line.
        kit.loft([row(-.0005, -.013), row(-.0055, -.007), row(-.0055, .007), row(-.0005, .013)], [BRASS, EDGE, BRASS], caps=False)
        # Caps over all eight corners.
        for sx in SIDES:
            for sy in SIDES:
                corner = [(.088, 0), (.088, .022)] + [(.022+.066*cos(a), .022+.066*sin(a)) for a in (pi/6, pi/3)] \
                    + [(.022, .088), (0, .088), (.018, .018)]
                corner = [(sx*(w/2-.0835+x), sy*(h/2-.0835+y)) for x, y in corner]
                for sz in SIDES:
                    kit.slab((0, h/2+.006, sz*(d/2-.026)), corner, .062, GOLD, .006)
    for s in SIDES:
        belt(kit, s*.196, h, d, .044, LEATHER, .007, .006, .034, 1 if low else 2)
        if low:
            kit.box((s*.196, h*.63, d/2+.010), (.060, .050, .012), GOLD, .002)
        else:
            buckle(kit, s*.196, h*.62, d/2+.013)
            plate(kit, (s*.196, h*.40, d/2+.006), .054, .018, BRASS, .010, .004)
    if low:
        kit.tube([(-.075, h, 0), (-.05, h+.07, 0), (.05, h+.07, 0), (.075, h, 0)], .016, LEATHER, 5, caps=False)
        return kit
    for x in (-.072, .072):
        plate(kit, (x, h*.80, d/2), .052, .034, GOLD, .013)
        plate(kit, (x, h*.80-.018, d/2+.002), .022, .032, EDGE, .016, .005)
    handle(kit, 0, h+.012, 0, .082, .062, .0125, LEATHER)
    label_tag(kit, (.092, h*.36, d/2+.004), -.20)
    return kit


def trunk(low=False):
    """A slatted cabin trunk with a bowed lid."""
    kit = Kit()
    w, h, d = .672, .43, .340
    n = 4 if low else 7
    arc = [(d/2*cos(pi*i/n), .335 + .095*sin(pi*i/n)) for i in range(n+1)]
    outline = [(d/2, .012)] + arc + [(-d/2, .012)]

    def across(x, grow_by, paint, width, bevel=.004):
        path = grow(outline[::1], grow_by) if grow_by else outline
        kit.slab((x, 0, 0), path, width, paint, bevel, Z*-1, Y)
    across(0, 0, shell(), w-.012, .010)
    for s in SIDES:
        across(s*(w/2-.016), .009, BRASS if low else GOLD, .034)
        across(s*.150, .007, OAK, .046)
    # The lid seam and the bottom rail, broken by no strap.
    for y, t, paint in ((.300, .016, BRASS), (.024, .034, OAK)):
        kit.box((0, y, 0), (w+.004, t, d+.012), paint, .003)
    if low:
        kit.box((0, .295, d/2+.012), (.085, .085, .018), GOLD, .003)
        return kit
    for s in SIDES:
        for y in (.09, .20, .345):
            kit.lathe((s*.150, y, d/2 + (.0055 if y < .33 else .002)), [(.012, 0), (0, .008)], EDGE, 6, FRONT)
        for sz in SIDES:
            for y in (.05, .262):
                plate(kit, (s*(w/2-.034), y, sz*(d/2-.002)), .076, .056, GOLD, .016, .006, Z*sz)
        # Leather lifting loops on the ends.
        x = s*(w/2+.002)
        kit.tube([(x, .19, -.07), (x+s*.016, .215, -.045), (x+s*.016, .215, .045), (x, .19, .07)], .010, LEATHER, 5)
    kit.slab((0, .285, d/2+.008), [(-.044, .046), (.044, .046), (.044, -.016), (.022, -.050), (-.022, -.050), (-.044, -.016)],
             .014, GOLD, .004)
    plate(kit, (0, .300, d/2+.014), .040, .062, EDGE, .010, .005)
    kit.lathe((0, .262, d/2+.013), [(.009, 0), (0, .006)], INK, 6, FRONT)
    for s in SIDES:
        plate(kit, (s*.247, .330, d/2-.004), .042, .058, GOLD, .012)
    label_tag(kit, (-.075, .150, d/2+.004), .16)
    return kit


def hatboxes(low=False):
    """Two stacked hat boxes tied with ribbon."""
    kit = Kit()
    n = 12 if low else 20
    ribbon = dye("cf3833ff")
    y = .004
    for r, h, body, lid, cx in ((.174, .245, shell(), shell(1.0), 0), (.140, .165, IVORY, shell(.86), .014)):
        c = np.array((cx, y, 0))
        low_edge = .008 if not low else 0
        kit.lathe(c, [(0, 0), (r-low_edge-.004, 0), (r-.004, low_edge+.001), (r-.004, h*.74)], body, n)
        if not low:
            for k in range(n//2):
                a = tau*(k*2+.5)/n
                d = X*cos(a) + Z*sin(a)
                kit.flat(c + d*(r-.0025) + Y*h*.37, [(-.008, -h*.35), (.008, -h*.35), (.008, h*.35), (-.008, h*.35)],
                         EDGE if body is IVORY else shell(.60), np.cross(Y, d), Y)
        kit.lathe(c, [(r-.004, h*.70), (r+.005, h*.70), (r+.005, h-.012), (r-.012, h), (0, h)],
                  lid, n)
        if not low:
            kit.lathe(c, [(r+.004, h*.735), (r+.0085, h*.77), (r+.004, h*.81)], GOLD, n)
        y += h
    top = np.array((.014, y, 0))
    # Ribbon over the small box, a cord handle and a bow.
    r = .140
    for axis, side in ((X, Z), (Z, X)):
        path = [axis*s for s in (-r-.007, -r-.007, r+.007, r+.007)]
        heights = (-.155, .003, .003, -.155)
        for a, b, ya, yb in zip(path, path[1:], heights, heights[1:]):
            q = [top + a + Y*ya, top + b + Y*yb]
            n0 = Y if abs(ya-yb) < .01 else unit(a)
            kit.box((q[0]+q[1])/2, (.030, np.linalg.norm(q[1]-q[0])+.004, .005), ribbon, .001,
                    np.column_stack([side, unit(q[1]-q[0]), np.cross(side, unit(q[1]-q[0]))]))
    if low:
        kit.ball(top + Y*.02, (.05, .02, .03), ribbon, 6, 4)
        return kit
    for s in SIDES:
        loop = [top + np.array((s*x, h, z)) for x, h, z in ((.006, .010, 0), (.045, .040, .012), (.078, .036, .010),
                                                            (.070, .010, .002), (.030, .008, 0))]
        rows = [[p + Z*.018*k, p - Z*.018*k] for p, k in zip(loop, (.5, .9, 1.1, 1.0, .5))]
        kit.loft(rows, ribbon, closed=False, caps=False, sheet=True)
        kit.loft([[p + Z*.018 + X*s*q, p - Z*.012 + X*s*q] for p, q in
                  ((top + np.array((s*.006, .010, .006)), 0), (top + np.array((s*.050, .008, .045)), .006),
                   (top + np.array((s*.085, .006, .070)), .012))], shade(ribbon, .86), closed=False, caps=False, sheet=True)
    kit.box(top + Y*.014, (.026, .022, .026), shade(ribbon, 1.1), .006)
    return kit


def luggage():
    write(OUT / "ocean_luggage.glb", {"Case": suitcase(), "CaseLow": suitcase(True), "Trunk": trunk(), "TrunkLow": trunk(True),
                                      "HatBox": hatboxes(), "HatBoxLow": hatboxes(True)})


# --------------------------------------------------------------------- rocks
# shore_rock.gdshader adds grain, strata tone and the wet line in world space.

GRASS, GRASS_LIGHT = dye("6f9742aa"), dye("93b552aa")


def cut_planes(seed, count, low=.70, high=1.0):
    rng = random.Random(seed)
    planes = []
    for i in range(count):
        a = tau*(i + rng.uniform(-.3, .3))/count
        tilt = rng.uniform(-.10, .42)
        planes.append((unit((cos(a), tilt, sin(a))), rng.uniform(low, high)))
    planes.append((unit((rng.uniform(-.25, .25), 1, rng.uniform(-.25, .25))), 1.0))
    return planes


def ledge(y, height):
    """Strata: hard beds stand proud of the soft seams between them."""
    f = (y / height) % 1.0
    return smooth(0, .16, f) * (1 - smooth(.80, 1.0, f))


def boulder(seed, n, rows, beds, depth, phase, moss=True, taper=.25, lean=(0, 0)):
    """Unit rock: radius within 1, foot at y=0 and crown at y=1.
    The phase keeps the soft seams off the waterline, where they would undercut."""
    kit = Kit()
    planes = cut_planes(seed, 7)
    grid = []
    for j in range(rows+1):
        t = j/rows
        ring = []
        for i in range(n):
            a = tau*(i + .5*(j % 2))/n
            flat = np.array((cos(a), 0, sin(a)))
            wall = 9.0
            for normal, reach in planes[:-1]:
                k = flat @ normal
                if k > .12:
                    wall = min(wall, (reach - normal[1]*t*.62) / k)
            wall = min(wall, 1.0) * (1 - taper*t*t)
            wall *= 1 - depth*(1 - ledge(t*beds + phase + .16*rough(flat*1.4, seed), 1))
            wall += .035*rough((flat[0]*2.6, t*3.1, flat[2]*2.6), seed)
            crown = 1 - .24*smooth(.25, 1, wall)*max(0, .5+rough(flat*1.1, seed+4))
            ring.append(np.array((flat[0]*wall + lean[0]*t, t*crown, flat[2]*wall + lean[1]*t)))
        grid.append(ring)
    # Close the crown over two shrinking rows.
    centre = np.mean(grid[-1], axis=0)
    for k, lift in ((.62, .055), (.26, .075)):
        grid.append([centre + (p-centre)*k + Y*(lift + .03*rough(p*2.2, seed+9)) for p in grid[-1 if k > .5 else -2]])
    limit = max(max(sqrt(p[0]**2+p[2]**2) for r in grid for p in r), 1e-6)
    top = max(p[1] for r in grid for p in r)
    grid = [[np.array((p[0]/limit, p[1]/top, p[2]/limit)) for p in r] for r in grid]

    def paint(j, i):
        p = grid[j][i]
        tone = shell(.80 + .10*rough(p*2.3, seed+2) + .06*(p[1]-.5))
        if moss and j >= rows:
            return mix(GRASS, GRASS_LIGHT, .5+rough(p*3, seed)) if j > rows else tone
        return tone
    kit.loft(grid, paint, caps=True, angle=27)
    return kit


def arch():
    """Sea arch. The throat ellipse is 4.27 m wide a side and springs at y=1.52."""
    kit = Kit()
    profile = [(15.2, -.3), (14.3, 1.5), (13.2, 2.7), (12.0, 3.3), (11.2, 4.7), (9.6, 5.25), (8.3, 6.9), (6.4, 7.35),
               (4.6, 6.75), (2.5, 6.95), (0, 6.45), (-2.2, 6.75), (-4.4, 7.15), (-6.2, 6.95), (-7.7, 7.75), (-9.0, 6.2),
               (-10.4, 5.35), (-11.4, 3.7), (-12.8, 3.1), (-13.9, 1.6), (-14.8, -.3)]

    def silhouette(d):
        best = 1e9
        for (x0, y0), (x1, y1) in zip(profile, profile[1:]):
            ex, ey = x1-x0, y1-y0
            det = d[0]*ey - d[1]*ex
            if abs(det) < 1e-9:
                continue
            t = (x0*ey - y0*ex)/det
            u = (x0*d[1] - y0*d[0])/det
            if t > 0 and -1e-6 <= u <= 1+1e-6:
                best = min(best, t)
        return best
    across = 76
    face, roof = 13, 4
    grid = []
    for i in range(across+1):
        s = i/across
        # Crowd the columns where the legs leave the water.
        a = pi*(s - .055*sin(tau*s))
        d = np.array((cos(a), sin(a), 0))
        inner = np.array((4.27*cos(a), 1.522 + 3.531*sin(a), 0)) if .10 < a < pi-.10 else None
        if inner is None:
            foot = np.sign(cos(a))
            inner = np.array((foot*4.27, 1.87*min(a, pi-a)/.10, 0))
        outer = d*silhouette(d)
        if sin(a) < .02:
            outer = np.array((np.sign(cos(a))*15.0, -.2, 0))
        span = outer - inner
        ring = []

        def bank(t, side):
            p = inner + span*t
            swell = 1.62 + 2.5*smooth(3.8, 8.5, abs(p[0]))*(1 - .45*smooth(2.0, 7.5, p[1]))
            swell -= 1.3*smooth(9.5, 15, abs(p[0]))
            rounding = sqrt(max(0, 1 - (max(0, t-.60)/.44)**2))
            z = swell*(.30 + .70*rounding)
            z *= 1 - .16*(1 - ledge(p[1] + .30*p[0]*.12 + .35*rough(p*.5, side), 1.18))
            z += .50*rough((p[0]*.55, p[1]*.45, side*7.3), 1) + .22*rough((p[0]*1.5, p[1]*1.2, side*3.1), 5)
            near = smooth(0, .16, t)
            z = z*near + (1.55 + .22*rough((p[0]*.8, p[1]*.8, side*5), 2))*(1-near)
            return p + Z*side*z + Y*.16*rough((p[0]*.9, side, p[2]), 3)*near
        for k in range(face+1):
            ring.append(bank(k/face, 1))
        for k in range(1, roof):
            u = k/roof
            p = ring[face]*(1-u) + bank(1, -1)*u
            ring.append(p + Y*(.30*sin(pi*u) + .24*rough(p*.8, 6)))
        for k in range(face, -1, -1):
            ring.append(bank(k/face, -1))
        for u in (.33, .67):
            p = ring[-1 if u < .5 else -2]*0 + bank(0, -1)*(1-u) + bank(0, 1)*u
            ring.append(p + d*.10*rough(p*1.3, 8))
        grid.append(ring)

    def paint(j, i):
        p = grid[j][i]
        tone = shell(.79 + .13*rough(p*.42, 2) + .07*rough(p*1.4, 3))
        green = face-1 <= i <= face+roof+1 and p[1] > 2.4
        if green:
            return mix(GRASS, GRASS_LIGHT, .45 + .8*rough(p*.7, 4))
        return tone
    kit.loft(grid, paint, caps=True, angle=36)
    return kit


def rocks():
    write(OUT / "ocean_shore_rocks.glb", {
        "BoulderA": boulder(3, 16, 11, 3, .17, .25), "BoulderB": boulder(11, 15, 10, 2, .19, .62, lean=(.14, .05)),
        "BoulderC": boulder(29, 14, 7, 1, .10, .02, False, .42),
        "Stack": boulder(47, 26, 20, 5, .13, .1, True, .34, (.10, -.06)),
        "SeaArch": arch()})


# -------------------------------------------------------------------- plants

def leaf_disc(kit, at, normal, r, petals, paint, heart, cup=.25):
    """A small open flower."""
    n = unit(normal)
    f = looking(n)
    u, v = f[:, 0], f[:, 2]
    at = np.asarray(at, float)
    for i in range(petals):
        a = tau*i/petals
        d, s = u*cos(a) + v*sin(a), v*cos(a) - u*sin(a)
        card(kit, [at, at + d*r*.72 - s*r*.40 + n*r*cup*.6, at + d*r + n*r*cup, at + d*r*.72 + s*r*.40 + n*r*cup*.6],
             n + d*.3, [shade(paint, .84), paint, paint, paint])
    kit.lathe(at + n*r*.02, [(r*.32, 0), (0, r*.24)], heart, 6, f)


def pad(kit, rng, at, r, sprigs, dark, light):
    """One umbrella pad of the stone pine: a lumpy cushion under needle sprigs."""
    at = np.asarray(at, float)
    seed = rng.uniform(0, 50)

    def surface(a, t):
        d = np.array((cos(a)*cos(t), sin(t), sin(a)*cos(t)))
        k = 1 + .22*rough(d*2.4, seed)
        h = r[1] if t > 0 else r[1]*.50
        return at + np.array((d[0]*r[0]*k, d[1]*h*k, d[2]*r[2]*k)), d
    rows = []
    n = 14
    angles = [-1.35, -.75, -.25, .15, .55, .95, 1.35]
    for t in angles:
        rows.append([surface(tau*i/n, t)[0] for i in range(n)])
    kit.loft(rows, lambda j, i: mix(shade(dark, .72), mix(dark, light, .35), j/6), angle=80)
    for i in range(sprigs):
        t = np.arcsin(-.22 + 1.2*(i+.5)/sprigs) if i < sprigs*.985 else 1.4
        a = i*2.39996 + rng.uniform(-.2, .2)
        p, d = surface(a, min(t, 1.45))
        out = unit(np.array((d[0], d[1]*1.5 + .35, d[2])))
        f = looking(out)
        length = rng.uniform(.15, .23)
        tone = mix(dark, light, .20 + .65*max(0, d[1]) + rng.uniform(-.14, .18))
        spin = rng.uniform(0, tau)
        for k in range(5):
            b = spin + tau*k/5
            side = f[:, 0]*cos(b) + f[:, 2]*sin(b)
            ray = unit(out*.75 + side*.80)
            wide = np.cross(ray, out)
            wide = unit(wide)*length*.17
            card(kit, [p - out*.03, p + ray*length*.50 - wide, p + ray*length, p + ray*length*.50 + wide], out + side*.35,
                 [shade(tone, .70), tone, shade(tone, 1.22), tone])


def stone_pine():
    kit, rng = Kit(), random.Random(41)
    bark, bark_light = dye("7c4a33ff"), dye("a9694aff")
    # The sea wind leans the trunk, then the leader straightens.
    spine = [np.array(p) for p in ((0, -.30, 0), (.03, .02, .01), (-.05, .42, .03), (-.21, .86, .02), (-.42, 1.26, -.03),
                                   (-.55, 1.64, -.02), (-.58, 1.98, .02))]
    n = 11
    rows = []
    for j, (p, r) in enumerate(zip(spine, (.30, .215, .160, .140, .128, .118, .10))):
        t = unit(spine[min(j+1, 6)] - spine[max(j-1, 0)])
        f = looking(t)
        rows.append([p + (f[:, 0]*cos(tau*i/n) + f[:, 2]*sin(tau*i/n))*r*(1 + .11*sin(i*2.9 + j*.8) + (.22*max(0, cos(i*2.3)) if j < 2 else 0))
                     for i in range(n)])
    kit.loft(rows, lambda j, i: mix(bark, bark_light, .5 + .5*sin(i*2.9 + j*1.7)), angle=60)
    pads = [((-1.62, 2.52, .10), (.80, .36, .64)), ((-.98, 2.66, -.66), (.74, .36, .60)), ((-.92, 2.80, .52), (.86, .42, .70)),
            ((-.10, 2.94, -.12), (.86, .42, .72)), ((.50, 2.68, .46), (.68, .33, .56)), ((.48, 2.62, -.62), (.66, .32, .54))]
    for i, (at, r) in enumerate(pads):
        at = np.array(at)
        start = spine[5] if i % 2 else spine[6]
        end = at - Y*r[1]*.25
        bend = start*.45 + end*.55 - Y*.17
        path = [start*(1-t)**2 + bend*2*t*(1-t) + end*t*t for t in (0, .25, .5, .75, 1)]
        kit.tube(path, [.085, .066, .052, .042, .032], bark if i % 2 else bark_light, 7, caps=False)
        dark = mix(PINE, MOSS, .15 + .10*(i % 3))
        pad(kit, rng, at, r, 72, dark, dye("9dbb55ff"))
    return kit


def cypress():
    kit, rng = Kit(), random.Random(7)
    dark, light = dye("1f6048ff"), dye("7cae58ff")
    kit.lathe((0, 0, 0), [(.17, -.35), (.125, .05), (.105, .50)], OAK, 9)
    height = 4.34

    def radius(t):
        return .53*(smooth(-.05, .16, t)**.8)*(1 - .22*smooth(.25, .6, t))*sqrt(max(0, 1 - max(0, t-.38)/.625))

    def surface(a, t):
        k = 1 + .17*rough((cos(a)*1.6, t*7, sin(a)*1.6), 5)
        r = radius(t)*k
        return np.array((r*cos(a), .20 + height*t*.965, r*sin(a)))
    n = 12
    rows = [[surface(tau*i/n, t)*np.array((.90, 1, .90)) for i in range(n)]
            for t in (.004, .05, .12, .22, .34, .46, .58, .70, .81, .90, .97, 1.0)]
    kit.loft(rows, lambda j, i: mix(shade(dark, .70), dark, j/9), angle=80)
    count = 760
    for i in range(count):
        t = ((i+.5)/count)**.92
        a = i*2.39996
        p = surface(a, min(t, .985))
        d = np.array((cos(a), 0, sin(a)))
        out = unit(d*(.50-.30*t) + Y*.95)
        side = np.cross(Y, d)*(1 if i % 2 else -1)
        ray = unit(out + side*rng.uniform(-.22, .22))
        length = rng.uniform(.24, .40)*(1-.35*t)
        wide = np.cross(ray, d)*length*.125
        tone = mix(dark, light, .10 + .45*t + rng.uniform(-.16, .42))
        base = p - d*.05
        card(kit, [base, base + ray*length*.45 - wide + d*.020, base + ray*length + d*.012, base + ray*length*.45 + wide + d*.020],
             d + Y*.35 + side*.3, [shade(tone, .66), tone, shade(tone, 1.25), shade(tone, .92)])
    return kit


def cushion(kit, rng, r, leaves, dark, light, length, narrow):
    rows = []
    n = 10
    for t in (-.35, .1, .5, .9, 1.35):
        rows.append([np.array((cos(tau*i/n)*cos(t)*r[0], sin(t)*r[1], sin(tau*i/n)*cos(t)*r[2]))*.74 for i in range(n)])
    kit.loft(rows, lambda j, i: shade(dark, .62 + .07*j), angle=80)
    spots = []
    for i in range(leaves):
        h = -.10 + 1.08*(i+.5)/leaves
        a = i*2.39996
        q = sqrt(max(0, 1-h*h))
        d = np.array((q*cos(a), h, q*sin(a)))
        p = d*np.array(r)*rng.uniform(.84, .97)
        b = rng.uniform(0, tau)
        f = looking(d)
        ray = unit(d*.62 + (f[:, 0]*cos(b) + f[:, 2]*sin(b))*.95 + Y*.15)
        size = length*rng.uniform(.8, 1.2)
        wide = unit(np.cross(ray, d + (.1, .2, .05)))*size*narrow
        tone = mix(dark, light, .2 + .6*max(0, h) + rng.uniform(-.15, .2))
        card(kit, [p, p + ray*size*.55 - wide, p + ray*size, p + ray*size*.55 + wide], d + Y*.2,
             [shade(tone, .72), tone, shade(tone, 1.2), tone])
        spots.append((p, d))
    return spots


def daisies():
    kit, rng = Kit(), random.Random(3)
    r = (.44, .27, .40)
    cushion(kit, rng, r, 124, dye("4d8238ff"), dye("9cbf4dff"), .125, .24)
    for i in range(13):
        a = i*2.39996 + .5
        h = .30 + .66*((i*5) % 13)/13
        q = sqrt(1-h*h)
        d = np.array((q*cos(a), h, q*sin(a)))
        leaf_disc(kit, d*np.array(r)*1.13, d + Y*.6, .066 if i % 3 else .078, 7, dye("ffffffff") if i % 3 else dye("ffd04aff"),
                  dye("ffb632ff") if i % 3 else dye("c86a22ff"))
    return kit


def thrift():
    """Sea thrift: a grassy tuft under round pink heads."""
    kit, rng = Kit(), random.Random(19)
    cushion(kit, rng, (.37, .20, .35), 74, dye("3f7a4bff"), dye("8fb760ff"), .19, .10)
    for i in range(10):
        a = i*2.39996
        q = .30*sqrt((i+.4)/10)
        foot = np.array((q*cos(a), .10, q*sin(a)))
        head = np.array((q*1.38*cos(a), rng.uniform(.31, .43), q*1.38*sin(a)))
        kit.tube([foot, foot*.5 + head*.5 + Y*.03, head], .007, MOSS, 3, caps=False)
        pink = mix(dye("f0587aff"), dye("ffa3a8ff"), rng.random())
        kit.ball(head, (.052, .040, .052), lambda h, c=pink: shade(c, .84 + .24*max(h, -.3)), 7, 4)
        for k in range(6):
            b = tau*k/6 + i
            d = np.array((cos(b), .55, sin(b)))
            side = np.array((-sin(b), 0, cos(b)))*.020
            p = head + d*.034
            card(kit, [p - side, p + d*.030, p + side], d, [pink, shade(pink, 1.2), pink])
    return kit


def plants():
    write(OUT / "ocean_plants.glb", {"StonePine": stone_pine(), "Cypress": cypress(), "Daisies": daisies(), "Thrift": thrift()})


# ------------------------------------------------------------------ cottages

def course(kit, rng, a, b, y, h, n, tone, step=.52, proud=.03):
    """One course of stones from a to b with uneven joints."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    length = np.linalg.norm(b-a)
    count = max(1, round(length/step))
    cuts = [0] + [length*(i + rng.uniform(-.22, .22))/count for i in range(1, count)] + [length]
    d = unit(b-a)
    for p, q in zip(cuts, cuts[1:]):
        plate(kit, a + d*(p+q)/2 + Y*y, q-p-.014, h-.014, shade(tone, rng.uniform(.84, 1.14)), proud*rng.uniform(.8, 1.25), .022, n)


def arched(w, h, r, steps=10):
    """Outline from the sill up: straight jambs to h, then a round head of rise r."""
    return [(-w, 0), (w, 0), (w, h)] + [(w*cos(pi*i/steps), h + r*sin(pi*i/steps)) for i in range(1, steps)] + [(-w, h)]


def tile_run(kit, rng, start, down, side, n, length, r, paint, segs=6):
    """One barrel tile lying down the slope, its lower lip thick and open."""
    rows = []
    for t, k, lift in ((0, .84, 0), (1, 1.0, .020)):
        c = start + down*length*t + n*lift
        rows.append([c + side*r*k*cos(pi*i/segs) + n*r*k*.88*sin(pi*i/segs) for i in range(segs+1)])
    c = start + down*length + n*.020
    lip = [c + side*r*.76*cos(pi*i/segs) + n*(r*.76*.88*sin(pi*i/segs)) for i in range(segs+1)]
    kit.loft(rows, paint, closed=False, caps=False, angle=60, toward=n)
    kit.loft([rows[1], lip], shade(paint, .74), closed=False, caps=False, toward=down)


def roof(kit, rng):
    ridge, eave = np.array((0, 4.590, 0)), np.array((2.23, 3.455, 0))
    back, front = -4.104, -.804
    slope = unit(eave-ridge)
    length = np.linalg.norm(eave-ridge)
    for s in SIDES:
        down = np.array((slope[0]*s, slope[1], 0))
        n = np.array((-slope[1]*s, slope[0], 0))
        mid = np.array((0, 4.590, (back+front)/2)) + down*length/2
        kit.box(mid - n*.045, (length, .085, front-back-.03), shade(TILE, .62), .004, np.column_stack([down, n, np.cross(down, n)]))
        count, rows = 15, 7
        pitch = (front-back)/count
        step = (length-.02)/rows
        for j in range(rows-1, -1, -1):
            for i in range(count):
                z = back + pitch*(i+.5)
                at = np.array((0, 4.590, z)) + down*(step*j + .01)
                tone = mix(TILE, dye("f08a4eff"), rng.uniform(0, .62))
                tile_run(kit, rng, at - n*.004, down, Z, n, step*1.10, pitch*.50, shade(tone, rng.uniform(.88, 1.06)), 5)
        # Bargeboards follow both gables. The lower one carries a gilt edge.
        for z in (front+.012, back-.012):
            p0 = np.array((0, 4.590, z)) - n*.100
            p1 = p0 + down*(length+.015)
            kit.box((p0+p1)/2, (length+.03, .165, .045), IVORY, .010, np.column_stack([down, n, np.cross(down, n)]))
            kit.box((p0+p1)/2 - n*.088 + Z*(.006 if z > -2 else -.006), (length, .026, .050), SAND, .006,
                    np.column_stack([down, n, np.cross(down, n)]))
        g = np.array((s*2.262, 3.392, 0))
        kit.tube([g + Z*(back+.03), g + Z*(front-.03)], .050, BRASS, 8)
    count = 9
    for i in range(count):
        z = back - .02 + (front-back+.04)*i/count
        tile_run(kit, rng, np.array((0, 4.600, z)), Z, X, Y, (front-back+.04)/count*1.10, .125, mix(TILE, dye("f08a4eff"), rng.random()*.5), 7)


def walls(kit, rng):
    front, back, half = -1.014, -3.894, 1.945
    tint = dye("ffeed6ff")

    def plaster(p):
        """Sun-bleached limewash, dusky under the eaves and at the foot."""
        k = 1 + .045*rough(p*1.1, 3) + .025*rough(p*3.7, 8)
        k -= .13*(1-smooth(1.0, 1.75, p[1])) + .12*smooth(2.9, 3.6, p[1])*(1-smooth(3.7, 4.1, p[1]))
        return shade(mix(tint, dye("f0c9a0ff"), .35*smooth(.05, .5, rough(p*.9, 12))), min(k, 1.03))
    n, m = 10, 7
    for z, facing in ((front, Z), (back, -Z)):
        rows = [[np.array((-half + 2*half*i/n, 1.0 + 2.55*j/m, z)) for i in range(n+1)] for j in range(m+1)]
        kit.loft(rows, lambda j, i, r=rows: plaster(r[j][i]), closed=False, caps=False, toward=facing)
        gable = [[np.array((-half + 2*half*i/n, 3.55, z)) for i in range(n+1)],
                 [np.array((-half + 2*half*i/n, 3.55 + .49*(1-abs(2*i/n-1)), z)) for i in range(n+1)],
                 [np.array((-half + 2*half*i/n, 3.55 + .975*(1-abs(2*i/n-1)), z)) for i in range(n+1)]]
        kit.loft(gable, lambda j, i, r=gable: plaster(r[j][i]), closed=False, caps=False, toward=facing)
    for s in SIDES:
        rows = [[np.array((s*half, 1.0 + 2.55*j/m, back + (front-back)*i/n)) for i in range(n+1)] for j in range(m+1)]
        kit.loft(rows, lambda j, i, r=rows: plaster(r[j][i]), closed=False, caps=False, toward=X*s)
        # Quoins alternate long and short round each front corner.
        for j in range(7):
            long = j % 2
            y, h = 1.33 + j*.325, .315
            tone = shade(SAND, rng.uniform(.92, 1.10))
            w = .36 if long else .23
            kit.box((s*(half-w/2+.018), y, front-.10+.018), (w, h, .20), tone, .016)
            d = .23 if long else .36
            kit.box((s*(half-.10+.018), y, front-d/2+.0165), (.20, h-.002, d), shade(tone, .97), .016)
        kit.box((s*(half-.05), 3.375, (front+back)/2), (.15, .09, 2.90), OAK, .012)
    # The limewash has worn through to the stone in places.
    for x, y, facing in ((-.98, 3.62, Z), (1.02, 3.70, Z), (-1.0, 2.02, X), (.35, 3.00, X), (.9, 1.72, X),
                         (-.9, 2.75, -X), (.55, 1.95, -X), (1.0, 3.05, -X)):
        u = np.cross(Y, facing)
        c = Z*front if facing[2] else X*facing[0]*half + Z*(front+back)/2
        for dx, dy, w in ((-.115, .058, .20), (.105, .058, .22), (0, -.058, .24), (.235, -.058, .19)):
            plate(kit, c + u*(x+dx) + Y*(y+dy), w, .100, shade(SAND, rng.uniform(.90, 1.08)), .012, .010, facing)
    # A footing course of rough stone below the limewash.
    for a, b, facing in (((-half-.03, 0, front), (-.72, 0, front), Z), ((.72, 0, front), (half+.03, 0, front), Z),
                         ((half, 0, front), (half, 0, back), X), ((-half, 0, back), (-half, 0, front), -X)):
        course(kit, rng, a, b, 1.085, .165, facing, SLATE, .34, .040)


def plinth(kit, rng):
    """The sea wall that carries the plot, from below the waterline."""
    x, front, back, top = 2.30, -.86, -3.96, .90
    kit.box((0, (top-2.05)/2, (front+back)/2), (2*x-.02, top+2.05, front-back-.02), shade(SLATE, .52), .01)
    heights = [.30, .27, .31, .28, .30, .29, .34, .34]
    y = top
    for h in heights:
        y -= h
        batter = 0
        for a, b, facing in (((-x, 0, front), (x, 0, front), Z), ((x, 0, front), (x, 0, back), X), ((-x, 0, back), (-x, 0, front), -X)):
            course(kit, rng, np.array(a)+facing*batter, np.array(b)+facing*batter, y+h/2, h, facing, SLATE, .56, .034)
    # Coping stones, then a turf bed set inside them.
    for a, b, facing in (((-x-.03, 0, front), (x+.03, 0, front), Z), ((x, 0, front), (x, 0, back), X), ((-x, 0, back), (-x, 0, front), -X)):
        a, b = np.array(a, float), np.array(b, float)
        count = round(np.linalg.norm(b-a)/.62)
        for i in range(count):
            c = a + (b-a)*(i+.5)/count - facing*.115
            size = np.linalg.norm(b-a)/count - .010
            box = (size, .105, .30) if facing[2] else (.30, .105, size)
            kit.box(c + Y*(top+.050), box, shade(SAND, rng.uniform(.88, 1.06)), .018)
    kit.box((0, .955, (front+back)/2-.1), (2*x-.34, .10, front-back-.30), MOSS, .01)


def window(kit, x, shutter, rng, blooms):
    at = np.array((x, 1.90, -1.014))
    w, h, r = .270, .70, .270
    glass = arched(w, h, r, 12)
    rows = [(0, .0), (.25, .2), (.5, .45), (.75, .7), (1, 1)]
    # The pane catches the sky toward its head.
    ys = [0, .24, .48, .70, .82, .92, .97]
    sheet = []
    for y in ys:
        half = w if y <= h else w*sqrt(max(0, 1-((y-h)/r)**2))
        sheet.append([at + np.array((-half, y, .016)), at + np.array((half*.1, y, .016)), at + np.array((half, y, .016))])
    kit.loft(sheet, lambda j, i: mix(dye("0f3352aa"), dye("4f9fc4aa"), j/6*.75 + (.22 if i == 0 else 0)), closed=False, caps=False, toward=Z)
    kit.rim(at, glass, [(-.004, .012), (-.002, .060), (.052, .066), (.066, .052), (.070, 0)], [shade(SAND, .72), SAND, shade(SAND, 1.05), shade(SAND, .85)])
    kit.rim(at, glass, [(-.030, .016), (-.030, .040), (-.002, .042)], IVORY)
    kit.box(at + (0, (h+r)/2-.01, .030), (.030, h+r-.04, .026), IVORY, .004)
    for y in (.34, .69):
        kit.box(at + (0, y, .029), (2*w-.03, .028, .022), IVORY, .004)
    kit.box(at + (0, -.035, .070), (2*w+.24, .062, .145), IVORY, .014)
    # Louvred shutters folded back against the wall.
    for s in SIDES:
        c = at + np.array((s*(w+.078+.105), .435, .030))
        for sx in SIDES:
            kit.box(c + (sx*.080, 0, 0), (.036, .93, .040), shutter, .006)
        for y in (-.445, .02, .445):
            brick(kit, c + (0, y, 0), (.13, .040, .036), shutter)
        for base in (-.395, .072):
            for j in range(6):
                brick(kit, c + (0, base + j*.066, -.002), (.128, .050, .010), shade(shutter, .86), turn_x(-.60))
        for y in (-.30, .30):
            plate(kit, c + (-s*.080, y, .020), .050, .030, BRASS, .008, .003)
    # A planted window box on two brackets.
    box = at + np.array((0, -.185, .100))
    kit.slab(box - Z*0, [(-.31, .10), (.31, .10), (.285, -.095), (-.285, -.095)], .175, shade(OAK, 1.05), .010)
    kit.box(box + (0, .098, 0), (.645, .030, .200), shade(OAK, 1.25), .007)
    for s in SIDES:
        brick(kit, box + (s*.20, -.118, -.020), (.030, .050, .12), IRON)
    for i in range(30):
        a = rng.uniform(-.29, .29)
        z = rng.uniform(-.055, .085)
        p = box + np.array((a, .105, z))
        hang = z > .05 and i % 2
        ray = unit((rng.uniform(-.5, .5), -.5 if hang else 1, .8 if hang else z*4))
        size = rng.uniform(.10, .15)
        wide = unit(np.cross(ray, Z + .1))*size*.24
        tone = mix(dye("3f7a38ff"), dye("8fbb4eff"), rng.random())
        card(kit, [p, p + ray*size*.5 - wide, p + ray*size, p + ray*size*.5 + wide], (ray[0]*.3, .6, .8),
             [shade(tone, .75), tone, shade(tone, 1.15), tone])
    for i in range(9):
        p = box + np.array((-.27 + .0675*i, .165 + .045*((i*3) % 4)/3, .045 + .035*(i % 2)))
        leaf_disc(kit, p, (rng.uniform(-.3, .3), .55, 1), .046, 5, blooms[i % len(blooms)], dye("ffd35aff"))


def door(kit, paint):
    at = np.array((0, 1.02, -1.014))
    w, h, r = .50, 1.46, .46
    frame = arched(w, h, r, 14)
    kit.flat(at + Z*.012, frame, INK)
    count = 6
    for i in range(count):
        x0, x1 = -w + 2*w*i/count + .006, -w + 2*w*(i+1)/count - .006
        top = lambda x: h + r*sqrt(max(0, 1-(x/w)**2)) - .006  # noqa: E731
        outline = [(x0, .012), (x1, .012), (x1, max(h*.9, top(x1))), ((x0+x1)/2, top((x0+x1)/2)), (x0, max(h*.9, top(x0)))]
        kit.slab(at + Z*.030, outline, .040, shade(paint, 1 + .07*sin(i*2.4)), .008)
    kit.box(at + (0, .10, .055), (2*w-.05, .16, .012), GOLD, .004)
    # Voussoirs round the head, dressed jambs below.
    for s in SIDES:
        for j in range(5):
            kit.box(at + (s*(w+.066), h*(j+.5)/5, .040), (.13 if j % 2 else .155, h/5-.010, .085), shade(SAND, 1.04-.05*(j % 2)), .012)
    n = 9
    for i in range(n):
        a, b = pi*i/n + .012, pi*(i+1)/n - .012
        pts = [(k*cos(q)*1.0, k2*sin(q)) for k, k2, qs in ((w, r, (a, (a+b)/2, b)), (w+.145, r+.145, (b, (a+b)/2, a))) for q in qs]
        key = i == n//2
        kit.slab(at + (0, h, .046 if key else .040), pts, .100 if key else .085, shade(SAND, 1.12 if key else 1.0 + .06*(i % 2)), .010)
    port = at + (0, 1.40, .052)
    kit.lathe(port, [(.190, 0), (.190, .020), (.178, .034), (.156, .034), (.142, .020), (.142, .008)], GOLD, 24, FRONT)
    kit.lathe(port, [(.143, .010), (.08, .016), (0, .018)], [dye("2f7fa8aa"), dye("6fc0d8aa")], 20, FRONT)
    for i in range(8):
        a = tau*i/8
        kit.lathe(port + (.167*cos(a), .167*sin(a), .032), [(.012, 0), (0, .008)], EDGE, 6, FRONT)
    for y in (.42, 1.02):
        kit.slab(at + (-.17, y, .056), [(-.31, -.028), (.24, -.018), (.31, 0), (.24, .018), (-.31, .028)], .012, IRON, .003)
        for x in (-.40, -.20, 0):
            kit.lathe(at + (x, y, .062), [(.014, 0), (0, .009)], shade(IRON, 1.3), 6, FRONT)
    kit.slab(at + (.375, .86, .056), rounded(.070, .19, .018, 2), .014, GOLD, .004)
    kit.lathe(at + (.375, .89, .060), [(.017, 0), (.015, .035), (.036, .050), (.043, .068), (.034, .088), (0, .096)], EDGE, 14, FRONT)
    kit.box((0, .995, -.925), (1.34, .055, .20), shade(SAND, 1.08), .016)


def chimney(kit, rng):
    x, z = -1.243, -3.30
    kit.box((x, 4.42, z), (.50, 1.36, .50), dye("fbe3c4ff"), .014)
    for y, w, h, tone in ((4.98, .58, .075, SAND), (5.055, .64, .075, TILE), (5.115, .56, .05, shade(TILE, .8))):
        kit.box((x, y, z), (w, h, w), tone, .014)
    for s in SIDES:
        kit.lathe((x+s*.125, 5.13, z), [(.085, 0), (.088, .02), (.072, .05), (.066, .22), (.082, .235), (.082, .265), (.055, .265), (.052, .10), (0, .10)],
                  [TILE]*5 + [shade(TILE, 1.15), INK, INK], 12)


def oculus(kit):
    at = np.array((0, 3.86, -1.014))
    kit.lathe(at, [(.205, .010), (.10, .016), (0, .018)], [dye("2f7fa8aa"), dye("6fc0d8aa")], 24, FRONT)
    kit.lathe(at, [(.275, 0), (.275, .045), (.262, .060), (.215, .060), (.200, .045), (.200, .008)], SAND, 28, FRONT)
    for q in (0, pi/2):
        kit.box(at + Z*.026, (.41, .024, .022), IVORY, .004, turn_z(q))


def awning(kit):
    """Striped canvas on a brass frame, with a scalloped valance."""
    stripes, width = 12, 3.86
    top, low = np.array((0, 3.36, -.985)), np.array((0, 3.03, -.10))
    for i in range(stripes):
        x0 = -width/2 + width*i/stripes
        x1 = x0 + width/stripes
        tint = BLUE if i % 2 else WHITE
        rows = []
        for j in range(6):
            t = j/5
            p = top*(1-t) + low*t - Y*.055*sin(pi*t)
            rows.append([p + X*x0, p + X*(x0+x1)/2 + Y*.010*sin(pi*t), p + X*x1])
        kit.loft(rows, lambda j, k, c=tint: shade(c, 1.0 - .05*j/5), closed=False, caps=False, angle=60, toward=Y)
        r = (x1-x0)/2
        c = low + X*(x0+x1)/2
        scallop = [(-r, .010), (-r, -.075)] + [(-r*cos(pi*k/8), -.075 - .098*sin(pi*k/8)) for k in range(1, 8)] + [(r, -.075), (r, .010)]
        kit.slab(c + Z*.010, scallop, .014, tint, 0)
        hem = [c + np.array((x, y, .019)) for x, y in scallop[1:-1]]
        kit.tube(hem, .009, GOLD, 3, caps=False)
    kit.tube([low + X*(-width/2-.03) + Y*.004, low + X*(width/2+.03) + Y*.004], .024, GOLD, 10)
    kit.box((0, 3.372, -.992), (width+.04, .060, .050), IVORY, .010)
    for s in SIDES:
        x = s*(width/2-.05)
        kit.tube([(x, 2.62, -.985), (x, 2.75, -.70), (x, 2.99, -.115)], .017, BRASS, 7)
        kit.lathe((x, 2.62, -1.014), [(.045, 0), (.040, .016), (0, .020)], GOLD, 10, FRONT)
        kit.ball(low + X*s*(width/2+.045) + Y*.004, .034, EDGE, 10, 6)


def hood(kit, rng):
    """A small tiled porch over the door."""
    for s in SIDES:
        kit.box((s*.70, 2.98, -.90), (.075, .30, .23), OAK, .012)
        kit.tube([(s*.70, 2.80, -.99), (s*.70, 2.88, -.86), (s*.70, 3.06, -.60)], .032, OAK, 6)
    down = unit((0, -.42, 1))
    n = np.array((0, down[2], -down[1]))
    top = np.array((0, 3.34, -1.0))
    frame = np.column_stack([X, n, np.cross(X, n)])
    kit.box(top + down*.27 - n*.03, (1.72, .055, .56), OAK, .010, frame)
    for j in (1, 0):
        for i in range(8):
            at = top + X*(-.77+.22*i) + down*(.27*j)
            tile_run(kit, rng, at, down, -X, n, .30, .109, shade(mix(TILE, dye("f08a4eff"), rng.uniform(0, .6)), rng.uniform(.9, 1.06)), 5)
    kit.box((0, 3.37, -1.0), (1.80, .07, .07), IVORY, .012)


def cottage(awned):
    kit, rng = Kit(), random.Random(12 if awned else 27)
    shutter = TEAL if awned else BLUE
    blooms = [RED, dye("ff8a73ff"), WHITE] if awned else [dye("ffc23cff"), WHITE, dye("ff8a4eff")]
    plinth(kit, rng)
    walls(kit, rng)
    roof(kit, rng)
    chimney(kit, rng)
    door(kit, BLUE if awned else dye("d2493aff"))
    for s in SIDES:
        window(kit, s*1.26, shutter, rng, blooms)
    if awned:
        oculus(kit)
        awning(kit)
    else:
        hood(kit, rng)
        kit.tube([(0, 4.115, -1.02), (0, 4.125, -.93)], .016, BRASS, 6)
    # A gilt boss hides the mitre of the bargeboards.
    for z, n in ((-.770, FRONT), (-4.138, FRONT @ turn_z(pi))):
        kit.lathe((0, 4.470, z), [(.105, 0), (.100, .020), (.070, .026), (.055, .044), (0, .050)], GOLD, 14, n)
    return kit


def cottages():
    write(OUT / "ocean_cottages.glb", {"CottageAwning": cottage(True), "CottageRing": cottage(False)})


if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    for title, build in {"moorings": moorings, "luggage": luggage, "rocks": rocks, "plants": plants, "cottages": cottages}.items():
        if not wanted or title in wanted:
            build()
