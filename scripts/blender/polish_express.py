"""Rebuilt exhibits of the Midnight Express hall and its Summit Run game.

Run with Blender --background --factory-startup --python this_file.py, with an
optional "-- hall" or "-- summit" to build one file. Authored in Godot metres
(+Y up, +Z front). Hall parts use the ironwork.gd palette: that script folds
them into its own paint, metal and glow batches by these finishes.
"""
import sys
from math import cos, sin, pi, tau, sqrt
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import hero_foundry_orbital_express_aurora_w2 as kit
from hero_foundry_orbital_express_aurora_w2 import (
    O, X, Y, Z, v, add, commit, export, radial, sweep, turn, disk, rod,
    bar, strut, tube, ball, chance, material, cuboid, fan, prism)

SIDES = (-1, 1)
brass = material("Station brass", "e79335", .52, .26)
honey = material("Station honey", "ffce72", .52, .26)
pine = material("Station pine", "103944", .52, .26)
jade = material("Station jade", "157572", .52, .26)
ink = material("Station ink", "111327", .52, .3)
matte = material("Clock black", "15182a", .05, .6)
gilt = material("Valley gilt", "ffcc6c", .1, .4, .3)
wine = material("Van burgundy", "7a1c3a", .05, .45)
wine_deep = material("Van burgundy shade", "4c1026", .05, .5)
oak = material("Station oak", "773e32", .05, .6)
oak_dark = material("Station oak shade", "442434", .05, .7)
ruby = material("Station ruby", "ca2548", .05, .5)
cream = material("Station porcelain", "ffecc8", .03, .4)
blue = material("Case navy", "2c57a8", .05, .5)
plum = material("Case plum", "7d3a78", .05, .5)
tan = material("Case tan", "d98a3c", .05, .5)
siding = material("Halt siding", "87473f", .03, .7)
siding_seam = material("Halt siding seam", "5d2f33", .03, .75)
gable = material("Halt gable boards", "17505a", .03, .65)
gable_seam = material("Halt gable seam", "0e343f", .03, .7)
stone = material("Halt stone", "3f4f7c", .03, .8)
snow = material("Halt snow", "dceaff", .02, .7)
snow_blue = material("Halt snow shade", "9db8ea", .02, .7)
lamp = material("Station lamplight", "ffdb8a", .0, .4, 1.5)
amber = material("Station window", "ffa03c", .0, .4, 1.5)
hot = material("Station window heart", "ffb95a", .0, .4, 1.5)
mint = material("Station mint", "64ffcb", .0, .4, 1.5)
glass = material("Lantern glass", "ffdb8a", .0, .3, 1.5)


# ------------------------------------------------------------------- Shapes
def outline(w, d, r, y, n=4):
    """Rounded rectangle in plan, wound for sweeping up along +Y."""
    r = min(r, w*.49, d*.49)
    pts = []
    for k, (sz, sx) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(n+1):
            a = (k+i/n)*pi/2
            pts.append(v(sx*(w/2-r)+r*sin(a), y, sz*(d/2-r)+r*cos(a)))
    return pts


def ring(c, r, wire, paint, axis=Z, n=32):
    """Wire hoop with a diamond section, enough for the size of these beads."""
    turn(c, axis, [(wire*sin(i*tau/4), r+wire*cos(i*tau/4)) for i in range(4)], paint, min(n, 32), True)


def stick(a, b, width, depth, paint, normal=Z):
    """Plain square bar for dial marks and numerals."""
    u = (b-a).normalized()
    cuboid((a+b)*.5, (b-a).length, width, depth, paint, u, normal.cross(u).normalized())


def slab(c, w, d, r, y0, y1, paint, cut=.012, n=4):
    """Rounded block between two heights with softened edges."""
    sweep([[c+p for p in outline(w-2*e, d-2*e, r-e, y, n)]
           for y, e in ((y0, cut), (y0+cut, 0), (y1-cut, 0), (y1, cut))], paint)


def loaf(profile, x0, x1, paint, cut=.03):
    """Extrude a counterclockwise (-z, y) outline along X with pillowed ends."""
    cz = sum(p[0] for p in profile)/len(profile)
    cy = sum(p[1] for p in profile)/len(profile)
    reach = max(sqrt((a-cz)**2+(b-cy)**2) for a, b in profile)
    k = 1-cut/reach
    sweep([[v(x, cy+(b-cy)*s, -(cz+(a-cz)*s)) for a, b in profile]
           for x, s in ((x0, k), (x0+cut*.35, 1-cut*.3/reach), (x0+cut, 1),
                        (x1-cut, 1), (x1-cut*.35, 1-cut*.3/reach), (x1, k))], paint)


def arched(half, height, drop=0.0, n=10):
    """Window outline (u, up), counterclockwise, with a round head."""
    return [(-half, -drop), (half, -drop)]+[
        (half*cos(pi*i/n), height+half*sin(pi*i/n)) for i in range(n+1)]


def boxed(half, height, drop=0.0):
    return [(-half, -drop), (half, -drop), (half, height+drop), (-half, height+drop)]


def frame(o, u, inner, outer, z0, z1, paint):
    n = u.cross(Y)
    sweep([[o+u*a+Y*b+n*z0, o+u*a+Y*b+n*z1, o+u*c+Y*d+n*z1, o+u*c+Y*d+n*z0]
           for (a, b), (c, d) in zip(inner, outer)], paint, True)


def pane(o, u, shape, z, paint):
    prism(shape, .02, paint, o+u.cross(Y)*z, u, Y)


def bay(o, u, width, top, half, sill, spring, depth, paint, n=10):
    """One bay of wall with a real arched opening. o is at the wall foot."""
    nrm = u.cross(Y)
    side = width*.5-half
    if sill > 0:
        cuboid(o+Y*sill*.5, width, sill, depth, paint, u)
    for s in SIDES:
        cuboid(o+u*s*(half+side*.5)+Y*(sill+top)*.5, side, top-sill, depth, paint, u)
    for i in range(n):
        a, b = (v(half*cos(pi*k/n), spring+half*sin(pi*k/n)) for k in (i, i+1))
        for s in SIDES:
            z = nrm*depth*.5*s
            quad = [o+u*a.x+Y*a.y+z, o+u*a.x+Y*top+z, o+u*b.x+Y*top+z, o+u*b.x+Y*b.y+z]
            add(quad, [(0, 1, 2, 3) if s > 0 else (3, 2, 1, 0)], paint)


def window(o, u, half, height, depth, trim, bars, lit, heart=None, sash=2):
    """Glazing and joinery for a bay. o is the middle of the sill on the face."""
    shape = arched(half, height)
    pane(o, u, shape, -depth*.72, lit)
    if heart:
        k = .74
        pane(o+Y*height*.1, u, [(a*k, b*k) for a, b in shape], -depth*.72+.006, heart)
    # The reveal and a raised moulded surround.
    frame(o, u, shape, arched(half+.012, height, .012), -depth, .0, bars)
    frame(o, u, arched(half-.004, height, -.004), arched(half+.075, height, .06), -.01, .035, trim)
    n = u.cross(Y)
    z = -depth*.5
    cuboid(o+Y*(height+half)*.5+n*z, .035, height+half, .035, bars, u)
    for i in range(1, sash+1):
        cuboid(o+Y*height*i/sash+n*z, half*2, .035, .035, bars, u)


def bead(o, u, w, h, r, paint):
    """Thin raised rectangle on a wall face, centred on o."""
    pts = [o+u*x*w*.5+Y*y*h*.5 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for a, b in zip(pts, pts[1:]+pts[:1]):
        d = (b-a).normalized()*r*.7
        rod(a-d, b+d, r, paint, 4)


def crest(o, u, s, rim=honey, heart=pine):
    n = u.cross(Y)
    for k, z, paint in ((1, .012, rim), (.62, .024, heart)):
        prism([(k*s, 0), (0, k*s), (-k*s, 0), (0, -k*s)], z, paint, o+n*z*.5, u, Y)
    for side in SIDES:
        for i in range(3):
            a = o+u*side*s*(1.08-i*.2)+Y*s*(.2-.27*i)+n*.012
            stick(a, a+u*side*s*(1.5-.24*i)+Y*s*.36, .12*s, .024, rim, n)


def drape(top, bottom, u, width, paint, shade, tie=.45, pleats=3):
    """Pleats gathered at a brass tie."""
    n = u.cross(Y)
    for i in range(pleats):
        k = i*2/(pleats-1)-1
        path = []
        for t in (0, .22, tie, .72, 1):
            gather = 1-.55*(1-min(1, abs(t-tie)/.4))
            path.append(top.lerp(bottom, t)+u*k*width*.5*gather+n*(.018 if i % 2 else 0))
        tube(path, width*.85/pleats, paint if i % 2 else shade, 5)
    p = top.lerp(bottom, tie)
    turn(p-Y*.022, Y, [(0, width*.42), (.022, width*.47), (.044, width*.42)], honey, 8)


def snow_roof(eave_x, eave_y, ridge_y, back, front, depth, under, trim, points=9):
    """Two thick, slightly uneven snow slabs over a boarded roof."""
    for side in SIDES:
        eave = v(side*eave_x, eave_y, 0)
        ridge = v(0, ridge_y, 0)
        slope = (ridge-eave).normalized()
        up = v(-slope.y*side, slope.x*side) if side > 0 else v(slope.y, -slope.x)
        if up.y < 0:
            up = -up
        rows, boards = [], []
        for k in range(points):
            z = Z*(back+(front-back)*k/(points-1))
            swell = depth*.14*sin(k*2.3+side)
            a, b = eave+z, ridge+z
            rows.append([a-slope*.03, a-slope*.06+up*depth*.55, a+slope*.08+up*(depth+swell),
                         a.lerp(b, .5)+up*(depth*.86-swell), b+Y*(depth*1.2+swell*.5), b])
            if k in (0, points-1):
                boards.append([a-up*.14, a, b, b-Y*.17])
        for r, paint in ((rows, snow), (boards, under)):
            sweep(r if side > 0 else [row[::-1] for row in r], paint)
        for k in range(points*2):
            p = eave+Z*(back+.1+(front-back-.2)*k/(points*2-1))+up*.02-slope*.02
            turn(p, -Y, [(0, .042), (.1+.3*chance(k, side), .004)], snow_blue, 5)
        for z in (back-.02, front+.02):
            strut(eave+Z*z-up*.1-slope*.03, ridge+Z*z-Y*.12, .24, .08, trim, Z)
            rod(eave+Z*z+up*.03, ridge+Z*z+Y*.04, .032, honey, 6)
    tube([v(0, ridge_y+depth*1.0, back+(front-back)*k/6) for k in range(7)], depth*.42, snow, 8)


def clock(c, r, hands=True):
    """Round station clock on a wall facing +Z; c is on the wall."""
    turn(c, Z, [(0, r*1.02), (.1, r*1.08), (.2, r*1.04), (.235, r*.96), (.2, r*.89), (.1, r*.87)], brass, 36, True)
    ring(c+Z*.215, r*1.0, .022, honey, Z, 32)
    disk(c+Z*.1, r*.9, .1, cream, Z, 36)
    prism([(r*.86*cos(tau*i/48), r*.86*sin(tau*i/48)) for i in range(48)], .012, lamp, c+Z*.156)
    for q, w in ((.8, .009), (.56, .006)):
        ring(c+Z*.164, r*q, w, brass, Z, 48)
    for i in range(12):
        ray = radial(tau*i/12)
        wide = i % 3 == 0
        stick(c+Z*.168+ray*r*(.6 if wide else .66), c+Z*.168+ray*r*.77, .1*r if wide else .05*r, .012, matte, Z)
    if hands:
        for a, reach, w in ((pi/2+.075, .72, .055), (pi/2+.24, .47, .08)):
            ray = radial(a)
            strut(c+Z*.186-ray*r*.14, c+Z*.186+ray*r*reach, w*r, .014, matte, Z)
        disk(c+Z*.2, r*.075, .04, brass, Z, 16)


# --------------------------------------------------------- Lantern, pendant
def lamp_head(o, k):
    """Round glazed cage, .47 k tall, standing on o."""
    n = 10
    p = lambda h: o+Y*h*k
    turn(p(0), Y, [(0, .09*k), (.022*k, .118*k), (.05*k, .1*k)], honey, n)
    turn(p(.045), Y, [(0, .09*k), (.06*k, .142*k), (.15*k, .17*k), (.25*k, .125*k)], glass, n)
    for i in range(5):
        a = radial(tau*i/5, X, Z)*k
        tube([p(h)+a*r for h, r in ((.05, .104), (.115, .162), (.2, .18), (.29, .13))], .012*k, brass, 3)
    turn(p(.285), Y, [(0, .1*k), (-.012*k, .172*k), (.01*k, .188*k), (.06*k, .1*k), (.095*k, .055*k)], honey, n)
    turn(p(.37), Y, [(0, .058*k), (.03*k, .024*k), (.055*k, .036*k), (.1*k, .004*k)], pine, 6)


def lantern():
    turn(O, Y, [(0, .13), (.028, .134), (.05, .07), (.095, .045), (.142, .082)], brass, 10)
    lamp_head(Y*.138, 1.0)
    commit("StationLantern", crease=.7)


def pendant():
    """Hangs 4.53 m below its origin on the roof rib."""
    turn(Y*-.36, Y, [(0, .05), (.03, .1), (.1, .19), (.16, .2), (.3, .12)], brass, 10)
    # Oval links turned a quarter against their neighbours.
    count = 9
    pitch = 2.72/count
    for i in range(count):
        c = Y*(-.42-pitch*(i+.5))
        u = X if i % 2 else Z
        n = Y.cross(u)
        pts = [c+u*.042*cos(tau*k/5+pi/2)+Y*(pitch*.66)*sin(tau*k/5+pi/2) for k in range(5)]
        rows = []
        for k, p in enumerate(pts):
            out = (p-c).normalized()
            rows.append([p+out*.014*cos(tau*j/3)+n*.014*sin(tau*j/3) for j in range(3)])
        sweep(rows, brass, True)
    top = -3.14
    turn(Y*(top-.12), Y, [(0, .09), (.05, .11), (.16, .03)], honey, 10)
    # Spun shade with a rolled rim and a pale reflector underneath.
    turn(Y*(top-.56), Y, [(0, .72), (.03, .74), (.07, .7), (.14, .52), (.25, .3), (.46, .1),
                         (.03, .66)], pine, 16, True)
    ring(Y*(top-.535), .73, .028, honey, Y, 16)
    turn(Y*(top-.5), Y, [(0, .62), (.07, .47), (.17, .27)], lamp, 12)
    # Slender stem and the same glazed head as the fence lanterns.
    turn(Y*(top-1.42), Y, [(0, .02), (.03, .06), (.07, .035), (.12, .09), (.2, .19)], brass, 10)
    lamp_head(Y*(top-1.24), 1.95)
    commit("PorterPendant", crease=.6)


# ------------------------------------------------------------- Driver's desk
def gauge(c, n, r, sweep_at, red):
    side = X
    up = n.cross(side)
    face = lambda a: side*cos(a)+up*sin(a)
    turn(c, n, [(-.03, r*1.05), (.02, r*1.14), (.05, r*1.1), (.06, r*1.0), (.035, r*.95), (-.03, r*.95)], brass, 28, True)
    turn(c, n, [(-.02, r*.97), (.028, r*.97)], cream, 28)
    for i in range(13):
        a = pi*1.25-i*pi*1.5/12
        long = i % 3 == 0
        stick(c+n*.031+face(a)*r*(.68 if long else .76), c+n*.031+face(a)*r*.88, r*(.06 if long else .03), .005,
              ruby if i >= red else ink, n)
    a = pi*1.25-sweep_at*pi*1.5
    strut(c+n*.038-face(a)*r*.18, c+n*.038+face(a)*r*.68, r*.06, .008, ruby, n)
    turn(c+n*.03, n, [(0, r*.13), (.018, r*.12), (.026, r*.05)], brass, 14)


def console():
    # Plinth, waisted cabinet and belt inside the 2.64 x 1.84 m footprint.
    slab(O, 2.5, 1.7, .16, 0, .1, ink, .02, 5)
    slab(O, 2.56, 1.76, .19, .085, .135, brass, .018, 5)
    slab(O, 2.44, 1.66, .15, .13, .64, pine, .01, 5)
    slab(O, 2.58, 1.78, .2, .62, .7, brass, .026, 5)
    slab(O, 2.5, 1.7, .17, .695, .73, oak, .014, 5)
    for s in SIDES:
        # Moulded fascias carry the sign at the front and a crest behind.
        u = X*s
        o = v(0, .385, s*.832)
        prism([(1.08, -.19), (1.08, .19), (-1.08, .19), (-1.08, -.19)], .03, jade if s < 0 else pine, o+Z*s*.012, u)
        bead(o+Z*s*.03, u, 2.16, .38, .014, brass)
        side = v(s*1.222, .385, 0)
        w = -Z*s
        prism([(.66, -.19), (.66, .19), (-.66, .19), (-.66, -.19)], .03, jade, side+X*s*.012, w)
        bead(side+X*s*.03, w, 1.32, .38, .014, brass)
        crest(side+X*s*.027, w, .1)
        for x in (-1.13, 1.13):
            for y in (.2, .57):
                disk(v(x, y, s*.832), .02, .014, honey, Z, 6)
    crest(v(0, .385, -.859), -X, .1)
    # Enamelled desk with a rolled brass nosing.
    slab(v(0, 0, -.14), 2.36, 1.34, .24, .725, 1.05, jade, .02, 6)
    slab(v(0, 0, -.14), 2.42, 1.4, .27, .96, 1.0, honey, .014, 6)
    slab(v(0, 0, -.14), 2.3, 1.28, .22, 1.045, 1.075, pine, .012, 6)
    # Backhead binnacle: three gauges on a sloped, rounded cowl.
    profile = [(-.32, 1.06), (-.3, 1.1), (.02, 1.36), (.075, 1.395), (.15, 1.41), (.24, 1.395), (.33, 1.34),
               (.42, 1.22), (.46, 1.06)]
    profile = profile[::-1]
    loaf(profile, -.84, .84, jade, .09)
    n = v(0, .32, .26).normalized()
    for x in (-.86, .86):
        path = [v(x*.985, b+.004, -a) for a, b in sorted(profile)]
        tube(path, .022, brass, 8)
    tube([v(x, 1.412, -.15) for x in (-.76, -.3, .3, .76)], .018, honey, 8)
    slope = lambda x, t: v(x, 1.1+.26*t, .3-.32*t)
    gauge(slope(0, .56)+n*.012, n, .15, .62, 10)
    gauge(slope(-.52, .52)+n*.012, n, .135, .3, 11)
    gauge(slope(.52, .52)+n*.012, n, .135, .78, 10)
    for x in (-.265, .265):
        for t, paint in ((.8, mint), (.52, lamp), (.24, ruby)):
            c = slope(x, t)
            turn(c, n, [(0, .036), (.018, .032)], brass, 10)
            turn(c+n*.012, n, [(0, .025), (.018, .016)], paint, 8)
    # Regulator and brake levers in slotted quadrants.
    for s, grip in ((-1, ruby), (1, mint)):
        x = s*.985
        for dx in (-.045, .045):
            prism([(.17*cos(pi*i/12), 1.075+.15*sin(pi*i/12)) for i in range(13)],
                  .016, brass, v(x+dx, 0, .16), -Z)
        foot, tip = v(x, 1.09, .16), v(x, 1.36, .3)
        rod(foot, tip, .02, honey, 10)
        rod(v(x-.06, 1.11, .16), v(x+.06, 1.11, .16), .03, ink, 12)
        turn(tip, (tip-foot).normalized(), [(-.02, .02), (0, .042), (.05, .054), (.1, .046), (.13, .016)],
             ruby if s < 0 else jade, 16)
        ring(tip, .04, .01, honey, (tip-foot).normalized(), 16)
        # Seats for the two mint lanterns.
        turn(v(s*1.0, 1.07, -.5), Y, [(0, .17), (.02, .17), (.035, .14)], brass, 20)
    # Column and four-spoked wheel, tilted toward the driver.
    hub = v(0, 1.102, .733)
    up = v(0, .78, -.62).normalized()
    axis = X.cross(up)
    rod(v(0, .87, .42), hub-axis*.02, .05, brass, 16)
    turn(v(0, .87, .44), axis, [(0, .12), (.05, .115), (.075, .07)], honey, 20)
    turn(hub, axis, [(.036*sin(tau*i/8), .367+.03*cos(tau*i/8)) for i in range(8)], oak, 32, True)
    for off in SIDES:
        turn(hub+axis*.027*off, axis, [(.008*sin(tau*i/4), .367+.008*cos(tau*i/4)) for i in range(4)], honey, 32, True)
    for j in range(4):
        ray = radial(pi/4+j*pi/2, X, up)
        turn(hub, ray, [(.05, .022), (.1, .015), (.28, .012), (.34, .02)], honey, 10)
        for off in SIDES:
            cross = ray.cross(axis)
            disk(hub+(ray+cross*off*.2).normalized()*.367+axis*.034, .012, .006, honey, axis, 6)
    turn(hub, axis, [(-.05, .06), (-.03, .095), (.035, .1), (.055, .085), (.065, .05)], brass, 24)
    turn(hub+axis*.055, axis, [(0, .066), (.016, .062)], pine, 24)
    for i in range(4):
        ray = radial(pi/4*i, X, up)
        reach = .052 if i % 2 == 0 else .032
        stick(hub+axis*.074-ray*reach, hub+axis*.074+ray*reach, .013, .006, honey, axis)
    # A copper pipe run and valve wheels dress the side facing the station.
    tube([v(-.9, 1.09, -.7), v(-.9, 1.2, -.7), v(-.82, 1.26, -.68), v(.82, 1.26, -.68), v(.9, 1.2, -.7),
          v(.9, 1.09, -.7)], .026, brass, 10)
    for x in (-.45, .45):
        ring(v(x, 1.26, -.76), .07, .011, ruby, Z, 20)
        rod(v(x, 1.26, -.68), v(x, 1.26, -.77), .014, honey, 8)
        for a in (0, pi/2):
            strut(v(x, 1.26, -.76)-radial(a)*.065, v(x, 1.26, -.76)+radial(a)*.065, .012, .01, ruby, Z)
    commit("DriverDesk", crease=.6)


# -------------------------------------------------------------- Baggage van
def case(o, w, d, h, paint):
    """A travelling case standing on o with straps, corner caps and a handle in front."""
    slab(o, w, d, .035, 0, h, paint, .014, 3)
    slab(o, w+.012, d+.012, .04, h*.62, h*.62+.014, honey, .003, 3)
    for s in SIDES:
        for z in SIDES:
            c = o+v(s*(w*.5-.03), h*.5, z*(d*.5-.03))
            for y in (-1, 1):
                cuboid(c+v(s*.004, y*(h*.5-.024), z*.004), .062, .054, .062, brass)
        cuboid(o+v(s*w*.27, h*.5, 0), .045, h+.008, d+.014, oak_dark)
        cuboid(o+v(s*w*.27, h*.62, d*.5+.008), .06, .05, .012, honey)
    tube([o+v(x*.09, h*.42+y, d*.5+z) for x, y, z in ((-1, 0, 0), (-.8, -.01, .03), (.8, -.01, .03), (1, 0, 0))],
         .01, oak_dark, 6)


def van():
    # Frame, spoked wheels, leaf springs and axle guards.
    cuboid(v(0, .47, 0), 4.2, .16, 2.3, ink)
    slab(O, 4.24, 2.84, .06, .52, .6, brass, .015)
    slab(O, 4.18, 2.78, .05, .595, .655, oak, .01)
    for s in SIDES:
        for f in SIDES:
            c = v(s*1.5, .32, f*1.2)
            n = Z*f
            turn(c, n, [(-.075, .25), (-.075, .335), (-.04, .335), (-.035, .315), (.05, .315), (.05, .25)], ink, 24, True)
            ring(c+n*.05, .283, .014, honey, Z, 24)
            for i in range(10):
                ray = radial(tau*i/10)
                rod(c+ray*.06, c+ray*.26, .019, ruby, 6)
            turn(c, n, [(-.06, .07), (.06, .07), (.09, .05), (.1, .02)], brass, 16)
            for dx in SIDES:
                strut(v(c.x+dx*.36, .5, f*1.34), v(c.x+dx*.1, .32, f*1.34), .055, .04, ink, Z)
            bar(v(c.x, .32, f*1.345), (.2, .17, .07), brass)
            disk(v(c.x, .32, f*1.385), .055, .02, honey, Z, 14)
            for j in range(4):
                cuboid(v(c.x, .43+j*.022, f*1.345), .62-j*.12, .018, .06, ink)
        rod(v(s*1.5, .32, -1.2), v(s*1.5, .32, 1.2), .04, ink, 8)
    for f in SIDES:
        rod(v(-1.05, .4, f*1.2), v(-.45, .27, f*1.2), .018, brass, 6)
        rod(v(1.05, .4, f*1.2), v(.45, .27, f*1.2), .018, brass, 6)
        rod(v(-.45, .27, f*1.2), v(.45, .27, f*1.2), .018, brass, 6)
    top = 2.74
    base = .65
    # Walls with recessed, curtained windows. The hatch stays open in front.
    def curtained(o, u, half, height, lit, heart):
        n = u.cross(Y)
        window(o, u, half, height, .1, honey, wine_deep, lit, heart)
        for s in SIDES:
            drape(o+u*s*(half-.07)+Y*(height+half*.5)-n*.035, o+u*s*(half-.055)+Y*.03-n*.035, u*s, .1, ruby, wine_deep, .6)

    for s in SIDES:
        o = v(s*1.66, base, 1.31)
        bay(o, X, .92, top-base, .27, .66, 1.4, .13, wine)
        curtained(o+Y*.66+Z*.065, X, .27, .74, amber, hot)
        bead(o+v(0, .32, .066), X, .7, .4, .012, honey)
        crest(o+v(0, .32, .066), X, .11, honey, jade)
    for i in range(5):
        o = v((i-2)*.84, base, -1.33)
        bay(o, -X, .84, top-base, .27, .66, 1.4, .12, wine)
        curtained(o+Y*.66-Z*.06, -X, .27, .74, amber, hot)
        inner = o+Y*.66+Z*.03
        pane(inner, X, arched(.27, .74), 0, amber)
        frame(inner, X, arched(.262, .74, -.004), arched(.33, .74, .06), .0, .06, brass)
        cuboid(inner+v(0, .5, .02), .035, 1.0, .03, oak)
        bead(o+v(0, .32, -.061), -X, .62, .4, .012, honey)
        prism([(.09, 0), (0, .11), (-.09, 0), (0, -.11)], .02, honey, o+v(0, .32, -.066), -X)
        prism([(.05, 0), (0, .062), (-.05, 0), (0, -.062)], .02, jade, o+v(0, .32, -.074), -X)
    for s in SIDES:
        u = -Z*s
        o = v(s*2.0, base, 0)
        bay(o, u, .8, top-base, .25, .92, 1.45, .13, wine_deep)
        window(o+Y*.92+X*s*.065, u, .25, .53, .1, honey, wine_deep, amber, hot, 1)
        bead(o+v(s*.068, .5, 0), u, .54, .62, .012, honey)
        frame(o+Y*.92-X*s*.06, -u, arched(.245, .53, -.004), arched(.31, .53, .06), .0, .045, brass)
        frame(o+X*s*.065, u, boxed(.385, 1.96), boxed(.43, 1.96, .03), -.01, .03, brass)
        disk(o+v(s*.09, .98, .33), .028, .03, honey, X, 12)
        rod(o+v(s*.09, .98, .33), o+v(s*.1, .98, .33), .012, honey, 6)
        ball(o+v(s*.11, .98, .33), .026, honey, 8)
        for z in SIDES:
            c = o+v(0, (top-base)*.5, z*.885)
            cuboid(c, .97, top-base, .13, wine, u)
            bead(c+v(s*.066, .28, 0), u, .72, 1.2, .012, honey)
            bead(c+v(s*.066, -.7, 0), u, .72, .42, .012, honey)
            crest(c+v(s*.066, .28, 0), u, .13, honey, jade)
            # Turned corner posts and curved grab irons.
            turn(v(s*2.055, base-.03, z*1.36), Y, [(0, .075), (.05, .075), (.08, .05), (1.99, .05), (2.03, .075), (2.12, .075)], brass, 10)
            tube([o+v(s*.07, .35, z*.52), o+v(s*.12, .4, z*.52), o+v(s*.12, 1.3, z*.52), o+v(s*.07, 1.35, z*.52)], .016, honey, 6)
    # Belt rails; the front ones stop at the hatch.
    for y, r, paint in ((base+.06, .028, brass), (base+.585, .022, honey), (top-.13, .024, honey)):
        rod(v(-2.06, y, -1.4), v(2.06, y, -1.4), r, paint, 8)
        for s in SIDES:
            rod(v(s*2.08, y, -1.32), v(s*2.08, y, 1.32), r, paint, 8)
            rod(v(s*1.2, y, 1.385), v(s*2.08, y, 1.385), r, paint, 8)
    for s in SIDES:
        turn(v(s*1.17, base-.02, 1.37), Y, [(0, .07), (.06, .07), (.09, .045), (1.86, .045), (1.9, .07), (1.98, .07)], brass, 10)
        drape(v(s*1.045, 2.5, 1.3), v(s*1.09, .95, 1.3), X*s, .19, ruby, wine_deep, .55, 5)
    # Barrel roof, boarded soffit, clerestory and rolled eaves.
    def bow(half, rise, y, n=18):
        return [(half*cos(pi*i/n), y+rise*sin(pi*i/n)) for i in range(n+1)]
    prism(bow(1.44, .37, top)+bow(1.36, .28, top-.02)[::-1], 4.2, wine, O, -Z)
    prism(bow(1.37, .29, top-.015)+bow(1.32, .23, top-.03)[::-1], 4.0, oak, O, -Z)
    for s in SIDES:
        prism(bow(1.4, .33, top-.04), .1, wine, X*s*1.97, -Z)
        for a, b in ([(-2.12, -1.36), (1.36, 2.12)] if s > 0 else [(-2.12, 2.12)]):
            rod(v(a, top, s*1.44), v(b, top, s*1.44), .034, honey, 10)
        for x in (2.09, 1.18):
            tube([v(s*x, b+.004, -a) for a, b in bow(1.445, .375, top)], .026, brass, 6)
        fan_c = v(s*2.022, top+.16, 0)
        crest(fan_c, -Z*s, .085)
    loaf([(-.62, 3.02), (.62, 3.02), (.62, 3.2), (-.62, 3.2)], -1.85, 1.85, jade, .03)
    prism(bow(.7, .13, 3.2), 3.84, wine, O, -Z)
    for s in SIDES:
        rod(v(-1.92, 3.2, s*.7), v(1.92, 3.2, s*.7), .022, honey, 8)
        for i in range(8):
            cuboid(v((i-3.5)*.44, 3.125, s*.625), .34, .07, .02, lamp)
    # Name board, hatch light, cargo deck and net racks.
    slab(v(0, 0, 1.385), 2.74, .1, .03, 2.56, 2.955, brass, .015)
    prism([(1.33, 2.6), (1.33, 2.915), (-1.33, 2.915), (-1.33, 2.6)], .02, wine, Z*1.44)
    for s in SIDES:
        crest(v(s*1.23, 2.757, 1.45), X, .042, honey, jade)
    cuboid(v(0, 2.545, 1.35), 2.2, .035, .05, lamp)
    slab(v(0, 0, .658), 2.1, 1.468, .04, .655, .895, jade, .012)
    slab(v(0, 0, .658), 2.14, 1.5, .05, .89, .932, honey, .012)
    bead(v(0, .782, 1.393), X, 1.3, .16, .009, honey)
    for s in SIDES:
        # Luggage shelf with a gallery rail and two hatboxes.
        cuboid(v(s*1.47, 2.02, -.68), .98, .04, 1.16, oak)
        rod(v(s*.98, 2.03, -1.26), v(s*.98, 2.03, -.1), .024, honey, 6)
        rod(v(s*.98, 2.13, -1.24), v(s*.98, 2.13, -.12), .012, honey, 5)
        for z in (-1.2, -.68, -.16):
            rod(v(s*.98, 2.03, z), v(s*.98, 2.13, z), .01, honey, 5)
        for z, q, paint in ((-.95, .2, jade), (-.42, .17, cream)):
            turn(v(s*1.3, 2.04, z), Y, [(0, q), (.17, q)], paint, 16)
            turn(v(s*1.3, 2.17, z), Y, [(0, q+.012), (.06, q+.012), (.07, q-.02)], ruby, 16)
    # Passengers' cases wait on the deck behind Suitcase 101.
    for x, y, w, d, h, paint in ((.47, 0, 1.0, .44, .2, blue), (.42, .2, .78, .38, .15, cream), (-.52, 0, .92, .46, .19, jade),
                                 (-.55, .19, .78, .4, .16, plum), (-.5, .35, .56, .34, .13, tan)):
        case(v(x, .932+y, .31), w, d, h, paint)
    turn(v(0, 2.9, -.2), Y, [(0, .04), (.02, .13), (.05, .16), (.08, .16)], lamp, 20)
    ring(v(0, 2.95, -.2), .165, .016, honey, Y, 20)
    commit("BaggageVan", crease=.6)


# ------------------------------------------------------------- Summit halt
def halt():
    """Front of the summit station: 10.5 m wide, porch and clock to +Z."""
    front = 1.84
    cuboid(v(0, 2.2, -.55), 8.5, 4.5, 4.2, siding)
    for i in range(-3, 4):
        x = i*1.18
        o = v(x, .05, front-.15)
        bay(o, X, 1.18, 3.4, .41, .62, 1.95, .3, siding)
        window(o+v(0, .62, .15), X, .41, 1.33, .26, honey, oak_dark, amber, hot, 3)
        cuboid(o+v(0, .56, .21), .98, .07, .16, oak_dark)
        cuboid(o+v(0, .6, .22), .92, .035, .13, snow)
        for y in (.14, .28, .42):
            cuboid(o+v(0, y, .152), 1.18, .02, .012, siding_seam)
    for k in range(8):
        x = (k-3.5)*1.18
        for j in range(11):
            y = .67+j*.17
            cuboid(v(x, y, front+.002), .36 if 0 < k < 7 else .3, .02, .012, siding_seam)
    for s in SIDES:
        cuboid(v(s*4.27, 2.25, front-.02), .22, 4.4, .24, oak_dark)
        for j in range(20):
            cuboid(v(s*4.252, .3+j*.21, -.5), .014, .022, 4.1, siding_seam)
        for z in (-1.7, -.2, 1.1):
            cuboid(v(s*4.26, 1.7, z), .05, 1.3, .74, amber)
            for dz in (-.37, 0, .37):
                cuboid(v(s*4.29, 1.7, z+dz), .05, 1.4, .06, oak_dark)
            for dy in (-.68, 0, .68):
                cuboid(v(s*4.29, 1.7+dy, z), .05, .06, .8, oak_dark)
    # Boarded gable with exposed framing and a band of high windows.
    apex = 7.36
    rise = lambda x: 4.42+(apex-4.42)*(1-abs(x)/4.4)
    prism([(-4.4, 4.42), (4.4, 4.42), (0, apex)], .26, gable, Z*(front-.17))
    for i in range(-9, 10):
        x = i*.44
        h = rise(x)-4.42-.1
        if h > .1:
            cuboid(v(x, 4.42+h*.5, front-.035), .045, h, .025, gable_seam)
    cuboid(v(0, 4.44, front+.02), 8.7, .2, .2, oak_dark)
    cuboid(v(0, 3.55, front-.02), 8.6, .1, .12, oak_dark)
    for s in SIDES:
        o = v(s*2.75, 3.66, front)
        cuboid(o+v(0, .33, -.03), 1.86, .6, .1, oak_dark)
        for i in range(4):
            cuboid(o+v((i-1.5)*.44, .33, .025), .35, .46, .03, hot)
            cuboid(o+v((i-1.5)*.44, .33, .045), .03, .46, .02, oak_dark)
        cuboid(o+v(0, .025, .06), 1.94, .06, .16, oak_dark)
        cuboid(o+v(0, .065, .06), 1.88, .03, .13, snow)
        strut(v(s*3.95, 4.5, front+.0), v(s*1.45, rise(1.45)-.16, front+.0), .15, .1, oak_dark, Z)
    # Clock with a sunburst surround over the porch.
    c = v(0, 5.047, front-.03)
    clock(c+Z*.03, 1.05)
    arc = [c+Z*.1+radial(pi*(-.09+1.18*i/28))*1.24 for i in range(29)]
    tube(arc, .035, honey, 6)
    for end in (arc[0], arc[-1]):
        ball(end, .07, brass, 8)
    for i in range(-1, 14):
        ray = radial(pi*i/12)
        a, b = c+Z*.08+ray*1.25, c+Z*.08+ray*(1.5 if i % 2 == 0 else 1.37)
        if b.y > rise(b.x)-.2:
            continue
        rod(a, b, .022, brass, 6)
        ball(b, .045 if i % 2 == 0 else .032, honey, 6)
    # Porch: boarded deck, cast columns with scrolled brackets, snowed roof.
    slab(v(0, 0, 2.38), 9.2, 1.1, .05, .06, .15, oak, .012)
    for i in range(1, 6):
        cuboid(v(0, .151, 1.83+i*.18), 9.1, .006, .02, oak_dark)
    for s in SIDES:
        for x in (1.77, 4.12):
            o = v(s*x, .15, 2.62)
            turn(o, Y, [(0, .17), (.06, .17), (.08, .13), (.5, .115), (.54, .15), (.6, .15), (.63, .09), (2.3, .075),
                        (2.34, .12), (2.4, .12), (2.44, .085), (2.62, .1), (2.76, .19), (2.9, .2)], jade, 12)
            for y, r in ((.57, .155), (2.37, .125), (2.8, .2)):
                ring(o+Y*y, r, .018, honey, Y, 12)
            for d in SIDES:
                if x > 4 and d == s:
                    continue
                tube([o+v(d*(.08+.62*(1-cos(a))), 2.3+.62*sin(a), 0) for a in [pi*i/12 for i in range(7)]], .026, brass, 5)
                rod(o+v(d*.1, 2.62, 0), o+v(d*.27, 2.75, 0), .018, brass, 5)
    slab(v(0, 0, 2.08), 9.66, 1.5, .05, 3.05, 3.3, pine, .02)
    rod(v(-4.84, 3.07, 2.83), v(4.84, 3.07, 2.83), .04, honey, 8)
    rows = []
    for k in range(17):
        x = -4.9+9.8*k/16
        swell = .025*sin(k*1.9)
        rows.append([v(x, 3.29, 1.3), v(x, 3.29, 2.88), v(x, 3.36+swell, 2.96), v(x, 3.46+swell, 2.9),
                     v(x, 3.52-swell, 2.5), v(x, 3.58+swell, 1.3)])
    sweep(rows, snow)
    for k in range(26):
        turn(v(-4.7+9.4*k/25, 3.32, 2.92), -Y, [(0, .035), (.09+.24*chance(k, 5), .003)], snow_blue, 5)
    # Hooks carry the porch lanterns.
    for x in (-3.2, -.95, .95, 3.2):
        rod(v(x, 3.06, 2.55), v(x, 2.97, 2.55), .02, honey, 8)
        disk(v(x, 3.045, 2.55), .07, .03, brass, Y, 12)
    snow_roof(4.92, 4.22, 7.6, -3.26, 2.72, .27, oak_dark, oak_dark)
    for s in SIDES:
        for z in (-2.4, -.9, .6):
            strut(v(s*4.3, 3.9, z), v(s*4.72, 4.24, z), .1, .1, oak_dark, Z)
    chimney = v(-2.72, 6.35, -1.09)
    cuboid(chimney, .72, 2.5, .72, stone)
    for j in range(8):
        cuboid(chimney+Y*(-.1+j*.17), .735, .02, .735, siding_seam)
    slab(chimney, .92, .92, .06, 1.22, 1.34, stone, .02)
    slab(chimney, .96, .96, .2, 1.33, 1.5, snow, .06)
    for i in range(9):
        side = SIDES[i % 2]
        ball(v(side*(4.6+.4*chance(i, 2)), .1, -1.8+i*.52), .36+.22*chance(i, 7), snow, 7, .55)
    commit("SummitHalt", crease=.6)


# ------------------------------------------------------------------- Valley
def spruce(height=4.0, tiers=6, n=11):
    """Snow-laden spruce. Every tier closes in a point inside the next one."""
    turn(O, Y, [(-.5, .05*height), (.3*height, .03*height)], kit.chalet_dark, 6)
    for j in range(tiers):
        f = j/(tiers-1)
        base = height*(.09+.68*f)
        top = height*(.4+.6*f) if j else height*.42
        r = height*(.27-.2*f)

        def rim(i, reach, rise):
            a = tau*i/n+j*1.1
            tip = i % 2
            k = r*reach*(1+(.13 if tip else -.1)+.06*sin(a*3+j))
            return v(cos(a)*k, base+(top-base)*rise-(.035*height*(1-f*.6) if tip else 0)*(1-rise), sin(a)*k)
        outer = [rim(i, 1, 0) for i in range(n)]
        edge = [rim(i, .84 if i % 3 else .66, .13 if i % 3 else .26) for i in range(n)]
        neck = [rim(i, .3, .58) for i in range(n)]
        apex = Y*top
        for i in range(n):
            h = (i+1) % n
            add([outer[i], outer[h], edge[h], edge[i]], [(0, 3, 2, 1)], kit.pine_mid if i % 3 == 0 else kit.pine_deep)
            add([edge[i], edge[h], neck[h], neck[i]], [(0, 3, 2, 1)], kit.snow_shade if (i+j) % 4 == 0 else kit.snow)
            add([neck[i], neck[h], apex], [(0, 2, 1)], kit.snow)
        fan([Y*(base+.05*height)]+outer+[outer[0]], kit.pine_deep)
    commit("ValleyPine", crease=.75)


def valley():
    """Light versions of the Aurora chalets, with a chapel and a spruce."""
    fine_ball, fine_turn, fine_tube = kit.ball, kit.turn, kit.tube
    spruce()
    kit.ball = lambda *a, **k: None
    kit.turn = lambda c, axis, profile, paint, n=6, closed=False: \
        None if paint is kit.snow_shade else fine_turn(c, axis, profile, paint, 6, closed)
    kit.tube = lambda points, radius, paint, n=5: fine_tube([points[0], points[-1]], radius, paint, 5)
    kit.chalet("ValleyLodge", 3.5, 2.5, 2, 1.25)
    kit.chalet("ValleyCabin", 2.7, 2.2, 1, 1.35)
    kit.ball, kit.turn, kit.tube = fine_ball, fine_turn, fine_tube
    # Chapel: small nave, lit rose window and a snow-capped bell spire.
    timber, dark, lit = kit.chalet_timber, kit.chalet_dark, kit.window_gold
    cuboid(v(0, -.25, -.3), 2.5, 1.2, 3.3, kit.chalet_stone)
    cuboid(v(0, 1.2, -.3), 2.3, 1.9, 3.1, timber)
    prism([(-1.15, 2.15), (1.15, 2.15), (0, 3.3)], 3.1, timber, -Z*.3)
    for s in SIDES:
        rows = []
        for z in (-2.1, 1.45):
            rows.append([v(s*1.45, 1.86, z), v(s*1.52, 2.0, z), v(s*1.36, 2.2, z), v(0, 3.62, z), v(0, 3.36, z)])
        sweep(rows if s > 0 else [r[::-1] for r in rows], kit.snow)
        strut(v(s*1.45, 1.82, 1.47), v(0, 3.32, 1.47), .13, .08, dark, Z)
        for z in (-1.2, -.3, .6):
            cuboid(v(s*1.16, 1.3, z), .04, .8, .34, lit)
        o = v(s*.72, .75, 1.26)
        prism(arched(.17, .62, 0, 6), .03, lit, o)
        cuboid(o+v(0, .38, .025), .035, .78, .02, dark)
        cuboid(v(s*1.13, 1.2, 1.24), .14, 1.9, .14, dark)
    cuboid(v(0, 1.7, 1.42), 1.0, 3.4, .62, timber)
    for y in (.36, 1.75, 3.36):
        cuboid(v(0, y, 1.42), 1.1, .1, .72, dark)
    prism(arched(.24, .72, 0, 8), .04, dark, v(0, .4, 1.74))
    prism(arched(.18, .66, 0, 8), .04, lit, v(0, .4, 1.755))
    disk(v(0, 2.3, 1.74), .28, .04, lit, Z, 14)
    ring(v(0, 2.3, 1.765), .29, .04, dark, Z, 14)
    for a in (0, pi/3, tau/3):
        strut(v(0, 2.3, 1.77)-radial(a)*.27, v(0, 2.3, 1.77)+radial(a)*.27, .035, .02, dark, Z)
    # Open belfry under the spire.
    for sx in SIDES:
        for z in (1.16, 1.68):
            cuboid(v(sx*.42, 3.8, z), .13, .8, .13, dark)
    cuboid(v(0, 3.75, 1.42), .6, .6, .28, lit)
    turn(v(0, 3.5, 1.72), Y, [(0, .16), (.05, .15), (.2, .09), (.28, .03)], gilt, 8)
    corners = [v(.72, 4.18, 2.05), v(.72, 4.18, .79), v(-.72, 4.18, .79), v(-.72, 4.18, 2.05)]
    tip = v(0, 6.5, 1.42)
    for k, paint, lift in ((1.0, dark, 0), (.92, kit.snow, .13)):
        base = [v(0, 4.18+lift, 1.42)+(p-v(0, 4.18, 1.42))*k for p in corners]
        add(base+[tip+Y*lift], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], paint)
    rod(tip, tip+Y*.55, .025, gilt, 5)
    ball(tip+Y*.55, .07, gilt, 6)
    commit("ValleyChapel", crease=.6)


# -------------------------------------------------- Summit Run, stage metres
s_teal = material("Stop enamel", "1a7a78", .2, .4)
s_seam = material("Stop enamel seam", "0b4550", .2, .45)
s_dark = material("Stop walnut", "4a2420", .08, .55)
s_stone = material("Stop stone", "4c6285", .04, .78)
s_gold = material("Stop brass", "f2c55c", .7, .25, .1)
s_bronze = material("Stop bronze", "ad6232", .55, .34)
s_lit = material("Stop lamplight", "ffca68", .0, .4, 1.3)
s_heart = material("Stop lamplight heart", "ffe3a0", .0, .4, 1.5)
s_red = material("Stop vermilion", "c42838", .2, .42)
s_red_deep = material("Stop vermilion shade", "7c1726", .15, .5)
s_steel = material("Stop nickel", "9ab9cc", .72, .25)
s_ink = material("Stop iron", "141a30", .3, .4)
s_cream = material("Stop porcelain", "fff0d0", .02, .4, .35)
s_snow = material("Stop snow", "e6f2ff", .02, .7, .12)


def station():
    slab(v(-.49, 0, 0), 9.2, 14.0, .12, -.68, -.05, s_stone, .04)
    slab(v(-.49, 0, 0), 9.24, 14.04, .14, -.1, 0, s_gold, .03)
    slab(v(-.49, 0, 0), 9.0, 13.8, .1, -.04, .012, s_stone, .01)
    slab(O, 7.0, 11.7, .08, 0, .5, s_stone, .04)
    cuboid(v(0, 2.45, 0), 6.0, 4.1, 10.8, s_dark)
    wall = 4.5

    def run(count, pitch, o, u, door):
        n = u.cross(Y)
        for i in range(count):
            p = o+u*(i-(count-1)*.5)*pitch
            entry = door and i == count//2
            sill = .06 if entry else .55
            half = pitch*.27
            bay(p, u, pitch, wall-.5, half, sill, 1.95, .3, s_teal)
            window(p+Y*sill+n*.15, u, half, 1.95-sill, .24, s_gold, s_dark, s_lit, s_heart, 3)
            if not entry:
                cuboid(p+Y*(sill-.07)+n*.23, half*2+.34, .11, .2, s_gold, u)
                cuboid(p+Y*(sill)+n*.23, half*2+.26, .06, .17, s_snow, u)
            else:
                cuboid(p+Y*.55+n*.0, half*1.96, .98, .16, s_dark, u)
                for s in SIDES:
                    bead(p+u*s*half*.5+Y*.55+n*.085, u, half*.72, .72, .02, s_gold)
            for s in SIDES:
                # Fluted piers part the boarded bays.
                q = p+u*s*pitch*.5+n*.17
                cuboid(q+Y*(wall-.5)*.5, .26, wall-.5, .14, s_seam, u)
                cuboid(q+Y*(wall-.5)*.5+n*.075, .07, wall-1.0, .03, s_gold, u)
                for y in (.12, wall-.72):
                    cuboid(q+Y*y+n*.02, .38, .2, .2, s_gold, u)
            for j in range(4):
                cuboid(p+Y*(2.95+j*.25)+n*.153, pitch, .035, .02, s_seam, u)

    run(5, 2.2, v(-3.15, .5, 0), Z, True)
    run(5, 2.2, v(3.15, .5, 0), -Z, False)
    run(3, 2.1, v(0, .5, 5.5), X, False)
    run(3, 2.1, v(0, .5, -5.5), -X, False)
    for s in SIDES:
        for z in SIDES:
            turn(v(s*3.24, 0, z*5.6), Y, [(0, .3), (.5, .3), (.56, .22), (.62, .17), (3.9, .15), (3.98, .24), (4.3, .28),
                                         (4.5, .28)], s_seam, 12)
            for y, r in ((.55, .24), (3.95, .22), (4.32, .29)):
                ring(v(s*3.24, y, z*5.6), r, .035, s_gold, Y, 12)
        # Boarded gables.
        u = X*s
        prism([(-3.3, 4.5), (3.3, 4.5), (0, 7.05)], .24, s_teal, Z*s*5.55, u)
        for i in range(-6, 7):
            h = 2.55*(1-abs(i*.48)/3.3)-.12
            if h > .15:
                cuboid(v(i*.48, 4.5+h*.5, s*5.68), .06, h, .03, s_seam)
    slab(O, 6.95, 11.75, .1, 4.38, 4.62, s_gold, .05)
    # Snow over a boarded roof, ridge along Z.
    finish = (snow, snow_blue, honey, oak_dark)
    globals().update(snow=s_snow, snow_blue=s_snow, honey=s_gold, oak_dark=s_dark)
    snow_roof(3.95, 4.55, 7.3, -6.2, 6.2, .36, s_dark, s_dark)
    globals().update(snow=finish[0], snow_blue=finish[1], honey=finish[2], oak_dark=finish[3])
    for s in SIDES:
        for i in range(6):
            z = (i-2.5)*2.2
            tube([v(s*3.36, 3.7, z), v(s*3.5, 4.1, z), v(s*3.78, 4.42, z)], .06, s_gold, 6)
    for z in (-2.6, 2.4):
        cuboid(v(1.6, 6.5, z), .9, 2.4, .9, s_stone)
        slab(v(1.6, 0, z), 1.15, 1.15, .08, 7.65, 7.82, s_bronze, .03)
        slab(v(1.6, 0, z), 1.2, 1.2, .25, 7.8, 8.04, s_snow, .08)
    # Clock case toward the arriving train, rose window on the far gable.
    c = v(0, 5.42, 5.67)
    turn(c, Z, [(0, 1.0), (.2, 1.06), (.3, 1.0), (.34, .92), (.28, .84), (.1, .82)], s_gold, 40, True)
    disk(c+Z*.14, .86, .16, s_cream, Z, 40)
    for i in range(12):
        ray = radial(tau*i/12)
        stick(c+Z*.225+ray*(.56 if i % 3 == 0 else .64), c+Z*.225+ray*.75, .1 if i % 3 == 0 else .055, .014, s_ink, Z)
    c = v(0, 5.42, -5.67)
    turn(c, -Z, [(0, .86), (.16, .9), (.24, .84), (.2, .74), (.02, .72)], s_gold, 36, True)
    disk(c-Z*.08, .75, .1, s_heart, Z, 36)
    for i in range(4):
        ray = radial(pi*i/4)
        strut(c-Z*.15-ray*.74, c-Z*.15+ray*.74, .06, .04, s_gold, -Z)
    disk(c-Z*.18, .2, .06, s_gold, Z, 20)
    # Wall lamps beside the platform door.
    for z in (-1.1, 1.1):
        p = v(-3.62, 3.0, z)
        tube([p+v(.2, -.2, 0), p+v(0, -.22, 0), p], .035, s_gold, 6)
        turn(p, Y, [(0, .08), (.05, .13), (.24, .15), (.34, .1)], s_heart, 14)
        turn(p+Y*.32, Y, [(0, .17), (.05, .14), (.12, .05), (.2, .01)], s_gold, 14)
    commit("MountainStation", crease=.6)
    # Hands share one shaft at the origin and point to twelve.
    for name, reach, wide, z in (("ClockMinute", .7, .075, .02), ("ClockHour", .46, .11, 0)):
        prism([(-wide*.5, -.14), (wide*.5, -.14), (wide*.5, reach-.12), (0, reach), (-wide*.5, reach-.12)],
              .016, s_ink, Z*z)
        disk(Z*(z+.012), .08 if z else .1, .03, s_gold, Z, 16)
        commit(name, crease=.6)


def buffer_stop():
    """Sprung end stop across three tracks. Faces the train at +Z."""
    w = 9.88
    for y, h in ((.46, .3), (.8, .3)):
        bar(v(0, y, 0), (w, h, .34), s_dark)
    bar(v(0, 1.06, 0), (w+.12, .16, .5), s_gold)
    for i in range(13):
        # Barber-pole enamel plates on the upper baulk.
        x = (i-6)*.74
        prism([(x-.3, .68), (x+.12, .68), (x+.3, .92), (x-.12, .92)], .03, s_red if i % 2 else s_cream, Z*.18)
    rows = []
    for k in range(15):
        x = -w*.5-.05+(w+.1)*k/14
        a = .03*sin(k*2.1)
        rows.append([v(x, 1.13, -.28), v(x, 1.13, .27), v(x, 1.2+a, .31), v(x, 1.3+a, .2), v(x, 1.34-a, -.08), v(x, 1.26, -.29)])
    sweep(rows, s_snow)
    for lane in (-3.36, 0, 3.36):
        for s in SIDES:
            x = lane+s*.72
            # Bent rail frame behind, coil spring and buffer head in front.
            tube([v(x, .02, .9), v(x, .1, .45), v(x, .55, .2)], .055, s_steel, 6)
            tube([v(x, .95, -.12), v(x, .5, -.6), v(x, .02, -1.25)], .07, s_steel, 6)
            c = v(x, .62, .17)
            turn(c, Z, [(0, .24), (.06, .24), (.1, .16)], s_bronze, 18)
            tube([c+Z*(.1+.3*k/30)+radial(k*tau/8)*.115 for k in range(31)], .024, s_steel, 4)
            rod(c, c+Z*.44, .06, s_ink, 10)
            turn(c+Z*.4, Z, [(0, .1), (.03, .27), (.07, .29), (.1, .27), (.125, .16)], s_red, 24)
            ring(c+Z*.475, .27, .018, s_gold, Z, 18)
    for x in (-w*.5+.1, -1.68, 1.68, w*.5-.1):
        bar(v(x, .56, 0), (.24, 1.1, .46), s_bronze)
        for y in (.46, .8):
            disk(v(x, y, .245), .06, .04, s_gold, Z, 10)
    for x in (-3.36, 0, 3.36):
        turn(v(x, 1.28, 0), Y, [(0, .16), (.05, .16), (.09, .09)], s_gold, 14)
        turn(v(x, 1.35, 0), Y, [(0, .09), (.06, .13), (.2, .14), (.28, .09)], s_lit, 14)
        turn(v(x, 1.62, 0), Y, [(0, .16), (.05, .13), (.11, .04), (.16, .01)], s_gold, 14)
    commit("BufferStop", crease=.6)


def trolley():
    """Bellhop's birdcage trolley. Suitcases land at y = .48."""
    slab(O, 1.36, 1.86, .24, .27, .37, s_gold, .025, 6)
    slab(O, 1.42, 1.92, .27, .3, .345, s_bronze, .02, 6)
    slab(O, 1.24, 1.74, .19, .365, .48, s_red, .035, 6)
    for x in SIDES:
        for z in SIDES:
            c = v(x*.46, .13, z*.66)
            turn(c-X*.04, X, [(0, .1), (.01, .13), (.07, .13), (.08, .1)], s_ink, 18)
            disk(c, .07, .1, s_gold, X, 14)
            for s in SIDES:
                strut(c+X*s*.062, c+v(s*.062, .17, .03), .05, .014, s_gold, X)
            path = [v(x*.56, .36, z*.8), v(x*.56, 1.5, z*.8)]
            path += [v(x*.56*cos(a), 1.5+.42*sin(a), z*.8) for a in [pi*.5*i/8 for i in range(1, 9)]]
            tube(path, .034, s_gold, 8)
            for y in (.5, 1.02, 1.48):
                turn(v(x*.56, y-.025, z*.8), Y, [(0, .04), (.025, .056), (.05, .04)], s_bronze, 10)
    rod(v(0, 1.92, -.8), v(0, 1.92, .8), .034, s_gold, 8)
    for z in (-.8, 0, .8):
        ball(v(0, 1.92, z), .07, s_gold, 12)
    turn(v(0, 1.95, 0), Y, [(0, .03), (.05, .08), (.1, .03), (.16, .05), (.22, .01)], s_gold, 12)
    commit("BellhopTrolley", crease=.6)


DIGITS = {"1": [[(-.2, .3), (.05, .5), (.05, -.5)], [(-.2, -.5), (.28, -.5)]],
          "0": [[(.3*cos(tau*i/16), .5*sin(tau*i/16)) for i in range(17)]]}


def number(c, u, up, size, paint):
    n = u.cross(up)
    for i, d in enumerate("101"):
        for path in DIGITS[d]:
            pts = [c+u*((i-1)*.74+a)*size+up*b*size for a, b in path]
            for a, b in zip(pts, pts[1:]):
                e = (b-a).normalized()*size*.05
                stick(a-e, b+e, size*.17, .004, paint, n)


def suitcase():
    """Suitcase 101 for the cab rack: .36 x .296 x .406, origin at its base."""
    w, h, d = .345, .262, .39
    slab(Y*0, w, d, .035, .006, .172, s_red, .012, 5)
    slab(Y*0, w, d, .035, .18, h, s_red, .02, 5)
    slab(Y*0, w-.006, d-.006, .032, .168, .184, s_red_deep, .002, 5)
    for y in (.166, .186):
        slab(Y*0, w+.007, d+.007, .038, y-.004, y+.004, s_gold, .002, 5)
    # Belts run round the short way, buckled on the driver's side.
    for x in (-.107, .107):
        for z in SIDES:
            cuboid(v(x, .132, z*(d*.5+.002)), .03, .25, .009, s_red_deep)
            cuboid(v(x, .176, z*(d*.5+.007)), .042, .04, .01, s_gold)
            cuboid(v(x, .176, z*(d*.5+.012)), .02, .018, .006, s_red_deep)
        cuboid(v(x, h+.002, 0), .03, .009, d-.02, s_red_deep)
    for x in SIDES:
        for z in SIDES:
            for y, s in ((.004, 1), (h+.002, -1)):
                c = v(x*(w*.5-.03), y, z*(d*.5-.03))
                turn(c, Y*s, [(0, .026), (.004, .034), (.03, .036), (.034, .03)], s_gold, 14)
    for x in SIDES:
        disk(v(x*.062, h+.006, 0), .017, .014, s_gold, Y, 12)
    tube([v(-.062, h+.004, 0), v(-.055, h+.026, 0), v(-.03, h+.034, 0), v(.03, h+.034, 0), v(.055, h+.026, 0),
          v(.062, h+.004, 0)], .011, s_red_deep, 8)
    # Brass-framed porcelain numbers on both ends.
    for s in SIDES:
        u = X*s
        c = v(0, .096, s*(d*.5+.001))
        bar(c, (.158, .108, .012), s_gold, u)
        bar(c+Z*s*.004, (.142, .092, .012), s_cream, u)
        number(c+Z*s*.0115, u, Y, .056, s_ink)
    commit("Suitcase101", crease=.6)


def hall_kit():
    for build in (lantern, pendant, console, van, halt, valley):
        build()
    export("express_station_kit")


def summit_kit():
    for build in (station, buffer_stop, trolley, suitcase):
        build()
    export("express_summit_stop")


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    wanted = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    wanted = wanted or ["hall", "summit"]
    for name, build in (("hall", hall_kit), ("summit", summit_kit)):
        if name in wanted:
            build()
