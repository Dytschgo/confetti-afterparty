"""Remake the Ember Foundry's plain objects in Godot metres (+Y up, +Z front).

Run with Blender --background --factory-startup --python this_file.py
[-- consoles key flowers court bridge flywheel beacon]. Everything goes to
assets/props/rebuild/foundry_<thing>.glb, except the Flywheel: it replaces the
one node of that name inside assets/scale/foundry.glb. No other mesh, node or
material of that file is touched, so run this after encore_halls.py.
"""
import json
import struct
import sys
import tempfile
from math import atan2, cos, hypot, pi, sin, sqrt, tan, tau
from pathlib import Path

import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
import hero_foundry_orbital_aurora as hero
from hero_foundry_orbital_aurora import (
    O, X, Y, Z, v, vertices, add, commit, export, radial, sweep, bar, grid, curve,
    chance, material, gold, edge, copper, ink, jade, steel, cream, fire, light,
    aqua, ruby, molten, pour)
from hero_foundry_orbital_express_aurora_w2 import (
    cuboid, fan, prism, istrian, istrian_shade, brick_venice, verdigris, iron,
    enamel_oxide, leaf_green, leaf_dark, petal_pink, petal_gold, petal_violet, bridge_dark)

HALL = HERE.parents[1] / "assets" / "scale" / "foundry.glb"
bronze = material("Aged bronze", "ab5727", .5, .32, .12)
amber = material("Amber button", "ff9a1f", .2, .12, .4)
court_brick = material("Court brick", "a94a36", .0, .8, .1)
court_brick_hot = material("Court brick fired", "c4603f", .0, .8, .1)
night_gold = material("Night gold", "e8992c", .72, .24, .06)
night_edge = material("Night champagne", "ffc463", .66, .2, .08)
night_copper = material("Night copper", "bf4c25", .7, .27, .05)
night_jewel = material("Night jewel", "1fd9d2", .25, .1, .55)
court_plinth_pale = material("Court plinth pale", "7c566a", .0, .8, .08)
court_mortar = material("Court mortar", "4b2a38", .0, .9, .05)
court_plinth = material("Court plinth", "6b4a5c", .0, .8, .08)
reveal = material("Hot reveal", "d9713a", .0, .7, .3)
pane_core = material("Furnace pane core", "ffc562", .0, .4, 1.6)
pane_hot = material("Furnace pane", "ff9f38", .0, .4, 1.4)
pane_mid = material("Furnace pane high", "f27626", .0, .4, 1.2)
pane_deep = material("Furnace pane crown", "cf4f26", .0, .4, 1.1)
soil = material("Potting soil", "2c1a20", .0, .95, .03)
petal_red = material("Geranium red", "f0364a", .0, .6, .45)
petal_white = material("Geranium cream", "fff0d8", .0, .6, .4)


# ------------------------------------------------------------------ Helpers
# Share of the requested segments that a build uses, set to suit the distance
# at which the player sees each object.
detail = 1.0


def sides(n):
    return n if n <= 6 else max(6, round(n*detail))


def turn(c, axis, profile, paint, n=28, closed=False):
    hero.turn(c, axis, profile, paint, sides(n), closed)


def disk(c, r, h, paint, axis=Y, n=24):
    hero.disk(c, r, h, paint, axis, sides(n))


def ring(c, r, wire, paint, axis=Z, n=48):
    turn(c, axis, [(wire*sin(i*tau/5), r+wire*cos(i*tau/5)) for i in range(5)], paint, n, True)


def tube(points, radius, paint, n=8):
    hero.tube(points, radius, paint, min(n, max(5, sides(n))))


def sphere(c, r, paint, axis=Y, stretch=1, n=18):
    turn(c, axis, [(stretch*r*sin(i*pi/8), max(.002, r*cos(i*pi/8))) for i in range(-4, 5)], paint, n)


def ball(c, r, paint, n=10, squash=1):
    hero.ball(c, r, paint, sides(n), squash)


def strut(a, b, width, depth, paint, normal=Z):
    """Small bars are plain blocks; a bevel on them would never be seen."""
    if min(width, depth) > .055:
        hero.strut(a, b, width, depth, paint, normal)
    else:
        u = (b-a).normalized()
        cuboid((a+b)*.5, (b-a).length, width, depth, paint, u, normal.cross(u).normalized())


def star(c, r, count=12):
    """The hall's folded sun, light enough to repeat."""
    for i in range(count):
        ray = radial(i*tau/count)
        flank = Z.cross(ray)*r*.082
        mid = c+ray*r*.3
        tip = c+ray*r*(1 if i % 2 == 0 else .69)
        ridge = mid+Z*r*.13
        fan([mid-flank, tip, ridge], gold)
        fan([tip, mid+flank, ridge], light)
    hero.turn(c, Z, [(0, r*.32), (r*.10, r*.32), (r*.13, r*.27)], light, 14)
    hero.turn(c, Z, [(r*.08, r*.27), (r*.17, r*.22), (r*.22, r*.12), (r*.235, .003)], gold, 14)


def rivets(points, axis, r=.035, paint=edge):
    for p in points:
        hero.turn(p, axis, [(0, r), (r*.55, r*.75), (r*.85, .004)], paint, 7)


def placed(start, origin, tilt=0.0, axis=X):
    """Move everything added since vertex index start into a tilted frame."""
    spin = Matrix.Rotation(tilt, 3, axis)
    for i in range(start, len(vertices)):
        vertices[i] = origin+spin @ vertices[i]


def rounded(hx, hz, r, y, steps=3):
    """Rounded rectangle, counterclockwise about +Y."""
    points = []
    for k, (sx, sz) in enumerate(((1, -1), (-1, -1), (-1, 1), (1, 1))):
        for i in range(steps+1):
            a = pi*.5*(k+i/steps)
            points.append(v(sx*(hx-r)+r*cos(a), y, sz*(hz-r)-r*sin(a)))
    return points


def block(outline, z0, z1, cut, paint):
    """A stone in the XY plane whose face draws in by cut. Outline runs CCW."""
    center = sum(outline, v())/len(outline)
    rows = [[p+Z*z0 for p in outline]]
    if z1-z0 > cut*2.5:
        rows.append([p+Z*(z1-cut) for p in outline])
    inner = []
    for p in outline:
        d = center-p
        inner.append(p+v(max(-cut, min(cut, d.x)), max(-cut, min(cut, d.y)))+Z*z1)
    # The back is always buried in a wall, so it stays open.
    sweep(rows+[inner], paint, False, False)
    add(inner, [tuple(range(len(inner)))], paint)


def rect(x0, x1, y0, y1):
    return [v(x0, y0), v(x1, y0), v(x1, y1), v(x0, y1)]


def frame(outline, r, paint, n=5):
    """A mitred wire around a closed outline."""
    rows = []
    count = len(outline)
    normal = (outline[1]-outline[0]).cross(outline[-1]-outline[0]).normalized()
    for i, p in enumerate(outline):
        a = (p-outline[i-1]).normalized()
        b = (outline[(i+1) % count]-p).normalized()
        out = (a+b).normalized().cross(normal)
        k = 1/max(.4, out.dot(a.cross(normal)))
        rows.append([p+out*k*r*cos(tau*j/n)-normal*r*sin(tau*j/n) for j in range(n)])
    sweep(rows, paint, True)


def face_plate(center, u, up, w, h, paint, rim, thick=.018, wire=.014):
    """A raised enamel panel with canted corners and a brass moulding."""
    n = u.cross(up)
    c = min(w, h)*.12
    a, b = w*.5, h*.5
    shape = [(-a+c, -b), (a-c, -b), (a, -b+c), (a, b-c), (a-c, b), (-a+c, b), (-a, b-c), (-a, -b+c)]
    sweep([[center+u*x+up*y+n*z for x, y in shape] for z in (-.01, thick)], paint)
    frame([center+u*x+up*y+n*thick for x, y in shape], wire, rim)


# ----------------------------------------------------------------- Consoles
def cabinet(body, panel, vent):
    """The cast shell all three share. The title plate is lettered in game."""
    for sx in (-1, 1):
        for sz in (-1, 1):
            turn(v(sx*.725, 0, sz*.425), Y, [(0, .055), (.012, .082), (.045, .09), (.075, .06), (.1, .05)], gold, 14)
    def shell(rows, paint, r=.085):
        sweep([rounded(hx, hz, r, y) for hx, hz, y in rows], paint)
    shell([(.80, .50, .065), (.832, .53, .085), (.832, .53, .155), (.812, .51, .18)], ink)
    shell([(.79, .49, .178), (.816, .514, .19), (.822, .52, .206), (.816, .514, .222), (.79, .49, .234)], gold)
    shell([(.785, .485, .23), (.765, .465, .27), (.728, .43, .33), (.705, .408, .41), (.70, .403, .50),
           (.70, .403, .84), (.705, .408, .91), (.728, .43, .98), (.765, .465, 1.03), (.785, .485, 1.06)], body)
    shell([(.79, .49, 1.055), (.815, .513, 1.07), (.815, .513, 1.32), (.80, .50, 1.335)], bronze)
    # Slim turned columns stand free of the waist and die into both flares.
    for sx in (-1, 1):
        for sz in (-1, 1):
            turn(v(sx*.742, .24, sz*.447), Y, [(0, .05), (.07, .05), (.09, .036), (.12, .046), (.15, .03),
                 (.40, .036), (.65, .03), (.68, .046), (.71, .036), (.73, .05), (.82, .05)], gold, 12)
    # Front: enamel panel, sun medallion and deco speed lines.
    face_plate(v(0, .665, .403), X, Y, 1.21, .50, panel, gold)
    c = v(0, .665, .421)
    disk(c+Z*.008, .222, .03, gold, Z, 36)
    disk(c+Z*.017, .198, .026, ink, Z, 36)
    start = len(vertices)
    star(O, .182, 16)
    placed(start, c+Z*.03)
    for side in (-1, 1):
        for k, (y, far) in enumerate(((-.09, .47), (-.045, .52), (0, .55), (.045, .52), (.09, .47))):
            strut(c+v(side*.255, y, .004), c+v(side*far, y, .004), .016, .016, gold if k % 2 == 0 else edge, Z)
        for y in (-.2, .2):
            rivets([c+v(side*.5, y, 0)], Z, .018)
    # Sides: a hot louvre behind bevelled slats.
    for side in (-1, 1):
        u = Z*-side
        at = v(side*.70, .665, 0)
        face_plate(at, u, Y, .60, .46, ink, gold)
        strut(at+X*side*.02-Z*.22, at+X*side*.02+Z*.22, .33, .008, vent, X)
        for k in range(6):
            y = -.165+k*.066
            strut(at+v(side*.036, y, -.25), at+v(side*.036, y, .25), .05, .014, bronze if k % 2 else copper,
                  v(side*.8, .6, 0).normalized())
        for z in (-.262, .262):
            strut(at+v(side*.036, -.19, z), at+v(side*.036, .19, z), .03, .03, gold, X)
    face_plate(v(0, .665, -.403), -X, Y, 1.15, .46, panel, bronze)
    rivets([v(x, y, -.421) for x in (-.5, .5) for y in (.5, .83)], -Z, .022)
    # Title plate. The lettering floats 9 mm off the dark board.
    bar(v(0, 1.2, .53), (1.60, .285, .052), gold)
    bar(v(0, 1.2, .557), (1.535, .235, .026), ink)
    frame([v(x, y, .567) for x, y in ((-.745, 1.105), (.745, 1.105), (.745, 1.295), (-.745, 1.295))], .0055, gold)
    for side in (-1, 1):
        disk(v(side*.70, 1.2, .572), .026, .014, edge, Z, 12)
    prism([(-.49, 1.31), (.485, 1.31), (.485, 1.335), (-.49, 1.61)], 1.56, bronze, O, Z, Y)
    # Sloping desk with a rolled lip.
    start = len(vertices)
    shell([(.80, .505, -.062), (.822, .523, -.05), (.826, .527, -.032), (.822, .523, -.014), (.80, .505, -.004)], gold, .07)
    shell([(.79, .495, -.02), (.79, .495, .004), (.782, .487, .01)], body, .07)
    for sx in (-1, 1):
        for sz in (-1, 1):
            rivets([v(sx*.735, .009, sz*.44)], Y, .024, gold)
    desk(start)


def desk(start):
    placed(start, v(0, 1.53, 0), .27)


def mushroom(c, r, dye):
    turn(c, Y, [(0, r*1.42), (.018, r*1.42), (.03, r*1.36), (.034, r*1.2)], ink, 28)
    turn(c, Y, [(.02, r*1.26), (.05, r*1.26), (.066, r*1.18), (.066, r*1.04)], gold, 28)
    turn(c, Y, [(.05, r), (.085, r), (.115, r*.93), (.138, r*.75), (.152, r*.45), (.157, .004)], dye, 28)


def glass_table():
    cabinet(cream, jade, fire)
    start = len(vertices)
    # Mosaic tray with a molten run through its four porcelain tiles.
    bar(v(-.13, .016, .0), (.80, .77, .026), bronze, X, -Z)
    frame([v(x, .026, z) for x, z in ((-.52, .375), (.26, .375), (.26, -.375), (-.52, -.375))], .016, gold)
    for x in (-.318, .058):
        for z in (-.182, .182):
            bar(v(x, .034, z), (.352, .34, .026), cream, X, -Z)
    run = [v(-.455, .05, -.18), v(-.13, .05, -.18), v(-.02, .05, -.18), v(.045, .05, -.13), v(.058, .05, -.05),
           v(.058, .05, .06), v(.075, .05, .14), v(.14, .05, .182), v(.31, .05, .182)]
    tube([p-Y*.008 for p in run], .046, copper, 10)
    tube([p+Y*.016 for p in run], .034, pour, 10)
    start_star = len(vertices)
    star(O, .125, 12)
    placed(start_star, v(-.318, .046, .182), -pi/2)
    # The mould the glass runs into.
    c = v(.47, .008, .182)
    turn(c, Y, [(0, .195), (.03, .195), (.045, .18), (.05, .165)], bronze, 32)
    turn(c, Y, [(.03, .17), (.062, .17), (.07, .155), (.052, .14), (.05, .004)], gold, 32)
    disk(c+Y*.055, .137, .012, pour, Y, 28)
    start_star = len(vertices)
    star(O, .118, 12)
    placed(start_star, c+Y*.06, -pi/2)
    # Ladle in a yoke, tipped over the head of the run.
    foot = v(-.625, .0, -.18)
    bar(foot+Y*.018, (.20, .40, .03), bronze, X, -Z)
    for side in (-1, 1):
        p = foot+Z*side*.17
        turn(p, Y, [(.03, .034), (.05, .034), (.07, .02), (.17, .018), (.185, .03), (.225, .03), (.24, .012)], gold, 12)
    pot = len(vertices)
    turn(O, Y, [(-.12, .02), (-.115, .06), (-.085, .1), (-.02, .125), (.06, .13), (.07, .142), (.09, .142),
                (.096, .13), (.085, .118), (.05, .112)], iron, 22)
    turn(O, Y, [(-.03, .127), (-.02, .134), (0, .134), (.01, .129)], gold, 22)
    disk(v(0, .052, 0), .113, .012, pour, Y, 22)
    for side in (-1, 1):
        turn(Z*side*.12, Z*side, [(0, .024), (.055, .024)], gold, 10)
    bar(v(.13, .088, 0), (.06, .07, .022), iron, X, -Z)
    placed(pot, foot+Y*.205, -.62, Z)
    tube(curve(foot+v(.15, .175, 0), foot+v(.19, .16, 0), foot+v(.19, .12, 0), foot+v(.19, .062, 0), 6), .019, pour, 8)
    # A finished sun, displayed on its little easel.
    c = v(.55, .175, -.33)
    for side in (-1, 1):
        strut(v(.55+side*.10, .008, -.27), v(.55+side*.07, .12, -.335), .02, .02, gold, Z)
    strut(v(.55, .008, -.44), v(.55, .15, -.35), .02, .02, gold, X)
    bar(v(.55, .035, -.285), (.24, .022, .04), gold)
    disk(c, .125, .022, amber, Z, 30)
    ring(c, .127, .017, gold, Z, 30)
    start_star = len(vertices)
    star(O, .108, 12)
    placed(start_star, c+Z*.012)
    desk(start)
    commit("GlassTable", crease=.6)


def punch_clock():
    cabinet(enamel_oxide, jade, molten)
    # Pressure gauge. The needle turns on its own pivot at (0, 1.53, -.221).
    c = v(0, 1.53, -.36)
    turn(c, Z, [(-.10, .40), (-.09, .455), (-.06, .468), (.06, .468), (.09, .455), (.10, .43)], enamel_oxide, 48)
    turn(c, Z, [(-.02, .468), (-.012, .48), (.012, .48), (.02, .468)], gold, 48)
    turn(c, Z, [(.09, .455), (.118, .458), (.146, .447), (.156, .43), (.146, .413), (.105, .405)], gold, 48)
    disk(c+Z*.105, .41, .012, cream, Z, 48)
    front = c+Z*.1115
    def zone(a0, a1, paint):
        count = max(3, round((a1-a0)*9))
        rows = [[front+radial(a0+(a1-a0)*i/count)*r+Z*.001 for i in range(count+1)] for r in (.385, .30)]
        grid(rows, paint)
    zone(2.2, 2.93, jade)
    zone(.95, 1.45, amber)
    zone(.21, .93, ruby)
    for i in range(3, 30):
        ray = radial(i*pi/32)
        strut(front+Z*.003+ray*(.275 if i % 4 == 0 else .335), front+Z*.003+ray*.385,
              .014 if i % 4 == 0 else .008, .004, ink, Z)
    for a in range(1, 8):
        rivets([c+radial(a*pi/8)*.43+Z*.155], Z, .013)
    bar(v(0, 1.607, -.168), (.88, .05, .035), gold)
    for side in (-1, 1):
        turn(v(side*.505, 1.60, -.36), Y, [(0, .05), (.03, .05), (.045, .033), (.17, .033), (.185, .048), (.21, .048),
             (.235, .02), (.25, .004)], gold, 14)
    start = len(vertices)
    mushroom(v(0, .008, .155), .165, ruby)
    # Bleed valve on the left, twin set screws on the right.
    hub = v(-.52, .06, .12)
    turn(v(-.52, .008, .12), Y, [(0, .06), (.02, .06), (.03, .03), (.06, .022)], bronze, 14)
    ring(hub, .105, .016, ruby, Y, 28)
    for k in range(5):
        ray = radial(tau*k/5, X, Z)
        strut(hub, hub+ray*.10, .018, .014, ruby, Y)
    disk(hub, .03, .036, gold, Y, 12)
    for z in (.02, .22):
        c = v(.52, .008, z)
        turn(c, Y, [(0, .075), (.012, .075), (.02, .06)], cream, 20)
        turn(c, Y, [(.01, .046), (.045, .046), (.055, .036), (.056, .004)], ink, 12)
        strut(c+v(0, .058, -.008), c+v(0, .058, -.038), .009, .005, light, Y)
    desk(start)
    commit("PunchClock", crease=.6)
    bar(v(0, .16, .009), (.03, .17, .012), ink)
    sweep([[v(-.022, -.075, z), v(.022, -.075, z), v(.014, .2, z), v(.003, .345, z), v(-.003, .345, z), v(-.014, .2, z)]
           for z in (0, .016)], ink)
    disk(Z*.016, .05, .02, gold, Z, 16)
    disk(Z*.028, .026, .012, ruby, Z, 12)
    commit("PressureNeedle", crease=.6)


def gantry_desk():
    cabinet(jade, ink, aqua)
    start = len(vertices)
    c = v(-.34, .01, .03)
    bar(c+Y*.008, (.60, .56, .02), gold, X, -Z)
    bar(c+Y*.014, (.57, .53, .02), ink, X, -Z)
    for k in range(4):
        ray = radial(k*pi/2, X, Z)
        flank = Y.cross(ray)*.045
        p = c+Y*.026+ray*.175
        fan([p+flank, p+ray*.065, p-flank], light) if Y.dot((ray*.065-flank).cross(-flank*2)) > 0 else fan(
            [p-flank, p+ray*.065, p+flank], light)
    # Folded boot, polished stick and a cherry ball.
    turn(c, Y, [(.02, .125), (.035, .13), (.05, .112), (.062, .116), (.076, .092), (.088, .096), (.102, .07),
                (.114, .074), (.128, .04)], iron, 24)
    ring(c+Y*.027, .13, .012, gold, Y, 28)
    top = c+v(-.02, .275, -.02)
    turn(c+Y*.11, top-c-Y*.11, [(0, .026), (.02, .02), (.13, .017), (.14, .03), (.155, .03)], steel, 12)
    sphere(top, .096, ruby, Y, 1, 22)
    mushroom(v(.36, .008, .07), .14, amber)
    # Three ready lamps on a small bridge at the back.
    bar(v(0, .115, -.40), (1.16, .19, .10), gold)
    bar(v(0, .115, -.345), (1.09, .135, .024), enamel_oxide)
    for x in (-.36, 0, .36):
        turn(v(x, .115, -.336), Z, [(0, .062), (.014, .062), (.022, .052)], gold, 18)
        turn(v(x, .115, -.33), Z, [(0, .048), (.022, .044), (.038, .028), (.044, .004)], aqua, 18)
    for x in (-.18, .18):
        for k in (-1, 0, 1):
            strut(v(x+k*.028, .075, -.33), v(x+k*.028, .155, -.33), .011, .012, gold, Z)
    for x in (-.54, .54):
        turn(v(x, .20, -.40), Y, [(0, .034), (.02, .034), (.034, .02), (.05, .026), (.066, .004)], gold, 12)
    desk(start)
    commit("GantryDesk", crease=.6)


def consoles():
    glass_table()
    punch_clock()
    gantry_desk()
    export("foundry_consoles")


# ---------------------------------------------------------------- Night Key
def key():
    """Lies along X, centred on its own origin, with the bow to the left."""
    bow = v(-2.12)
    turn(bow, Z, [(-.10, .80), (-.125, .84), (-.10, .90), (-.06, .97), (0, 1.0), (.06, .97), (.10, .90), (.125, .84),
                  (.10, .80), (0, .775)], night_gold, 100, True)
    for z in (-1, 1):
        ring(bow+Z*z*.112, .86, .022, molten, Z, 72)
    # Eight small rings carry a jewelled boss: openwork, but clearly round.
    for i in range(8):
        ray = radial(tau*(i+.5)/8)
        ring(bow+ray*.60, .185, .042, night_copper if i % 2 else night_gold, Z, 26)
        sphere(bow+ray*.60, .052, night_edge, Z, 1.3, 10)
        for z in (-1, 1):
            a = bow+radial(tau*i/8)*.86+Z*z*.12
            turn(a, Z*z, [(-.02, .085), (.012, .085), (.026, .066)], night_edge, 16)
            turn(a, Z*z, [(0, .062), (.03, .056), (.052, .034), (.058, .004)], night_jewel, 14)
    ring(bow, .375, .05, night_gold, Z, 40)
    ring(bow, .30, .03, night_edge, Z, 40)
    for z in (-1, 1):
        turn(bow, Z*z, [(0, .28), (.05, .28), (.07, .24), (.075, .2)], night_copper, 32)
        turn(bow, Z*z, [(.04, .205), (.085, .195), (.13, .14), (.15, .07), (.155, .004)], night_jewel, 24)
    # A crown of finials around the outside.
    for i in range(1, 8):
        a = pi+(i-4)*.42
        ray = radial(a)
        big = i % 2 == 0
        turn(bow+ray*.97, ray, [(0, .06), (.03, .07), (.055, .035), (.08, .05), (.12, .058) if big else (.1, .045),
                                (.15, .035) if big else (.12, .02), (.175, .004) if big else (.135, .004)], night_edge if big else night_gold, 12)
    # Turned shaft: collars, a rope twist, three jewelled knops and the tip.
    def lathe(profile, paint, n=24):
        turn(O, X, profile, paint, n)
    lathe([(-1.16, .10), (-1.13, .20), (-1.08, .235), (-1.03, .20), (-1.0, .15), (-.96, .15), (-.93, .22), (-.88, .255),
           (-.83, .22), (-.80, .165), (-.72, .15)], night_gold)
    rows = []
    for j in range(19):
        x = -.74+j*.84/18
        rows.append([v(x)+radial(-tau*i/20+j*.17, Y, Z)*(.142+.022*cos(5*tau*i/20)) for i in range(20, 0, -1)])
    sweep(rows, night_copper)
    lathe([(.08, .15), (.11, .20), (.15, .215), (.19, .18), (.22, .14)], night_edge)
    for x in (.42, .80, 1.18):
        lathe([(x-.20, .135), (x-.17, .16), (x-.13, .19), (x-.07, .235), (x, .25), (x+.07, .235), (x+.13, .19),
               (x+.17, .16), (x+.20, .135)], night_gold)
        for z in (-1, 1):
            at = v(x, 0, z*.215)
            turn(at, Z*z, [(0, .15), (.03, .15), (.045, .125)], night_edge, 20)
            turn(at, Z*z, [(.02, .115), (.055, .10), (.085, .06), (.095, .004)], night_jewel, 18)
    for x in (.61, .99):
        lathe([(x-.035, .16), (x-.015, .19), (x+.015, .19), (x+.035, .16)], night_copper)
    lathe([(1.35, .14), (1.40, .21), (1.45, .225), (1.50, .21), (1.55, .15), (1.58, .15)], night_edge)
    lathe([(1.55, .15), (2.90, .15)], night_gold)
    for x in (1.64, 2.86):
        lathe([(x-.04, .15), (x-.02, .185), (x+.02, .185), (x+.04, .15)], night_copper)
    lathe([(2.88, .15), (2.92, .23), (2.97, .24), (3.02, .19), (3.05, .12), (3.09, .14), (3.13, .12), (3.17, .004)], night_edge)
    # The bit: two stepped wards on a common web, with chamfered faces.
    def ward(shape, depth, paint, cut=.028):
        outline = [v(x, y) for x, y in shape]
        count = len(outline)
        inner = []
        for i, p in enumerate(outline):
            a = (p-outline[i-1]).normalized()
            b = (outline[(i+1) % count]-p).normalized()
            inner.append(p+Z.cross(a)*cut+Z.cross(b)*cut)
        d = depth*.5
        sweep([[p-Z*d for p in inner], [p-Z*(d-cut) for p in outline], [p+Z*(d-cut) for p in outline],
               [p+Z*d for p in inner]], paint)
    ward([(1.76, -.98), (2.02, -.98), (2.02, -.80), (2.13, -.80), (2.13, -.98), (2.26, -.98), (2.26, -.42),
          (2.42, -.42), (2.42, -.72), (2.54, -.72), (2.54, -.56), (2.64, -.56), (2.64, -.86), (2.78, -.86), (2.78, -.08), (1.76, -.08)],
         .17, night_gold)
    for z in (-1, 1):
        tube([v(1.84, -.86, z*.085), v(1.84, -.25, z*.085), v(2.70, -.25, z*.085), v(2.70, -.74, z*.085)], .018, molten, 6)
        turn(v(2.05, -.52, z*.08), Z*z, [(0, .11), (.02, .11), (.035, .085)], night_edge, 18)
        turn(v(2.05, -.52, z*.08), Z*z, [(.01, .08), (.045, .065), (.06, .004)], night_jewel, 16)
    # Two shackles sit in the grooves of the shaft and take the chains.
    for x in KEY_HANGERS:
        ring(v(x), .195, .036, night_edge, X, 26)
        turn(v(x, .195), Y, [(0, .06), (.05, .055), (.07, .03), (.075, .004)], night_copper, 14)
    commit("NightKey", crease=.6)
    key_hangers()
    export("foundry_night_key")


# Where the shaft hangs, and the height of the north arch behind each point.
KEY_HANGERS = {-.98: 2.43, 1.61: 2.12}
KEY_SHEAVE = 2.36


def key_hangers():
    """Brackets reach forward from the north arch. Same origin as the key; the
    chains start on top of the shackles, so they can shorten from there."""
    for x, arch in KEY_HANGERS.items():
        foot = v(x, arch, -1.27)
        turn(foot, Z, [(-.12, .25), (.03, .25), (.05, .225), (.05, .13), (.13, .10)], night_gold, 28)
        rivets([foot+Z*.045+radial(tau*(i+.5)/6)*.185 for i in range(6)], Z, .03)
        head = v(x, KEY_SHEAVE)
        tube(curve(foot+Z*.1, foot+v(0, .25, .45), head+v(0, .55, -.35), head+v(0, .2, -.02), 9), .058, iron, 10)
        tube(curve(foot+Z*.12, foot+v(0, -.32, .3), foot+v(0, -.22, .75), foot+v(0, .16, .62), 9), .032, night_gold, 7)
        for side in (-1, 1):
            turn(head+X*side*.052, X*side, [(0, .20), (.022, .20), (.034, .185), (.034, .07), (.06, .06), (.07, .004)], night_gold, 28)
        turn(head, X, [(-.05, .165), (-.02, .13), (.02, .13), (.05, .165)], iron, 24)
        sphere(head+Y*.23, .07, night_edge)
    commit("KeyBrackets", crease=.6)
    base, top = .24, KEY_SHEAVE-.12
    count = 14
    pitch = (top-base)/count
    for x in KEY_HANGERS:
        for i in range(count):
            side = X if i % 2 else Z
            c = v(x, pitch*(i+.5))
            h = pitch*.5+.022
            frame([c+side*a+Y*b for a, b in ((.052, -h*.5), (.052, h*.5), (.026, h), (-.026, h), (-.052, h*.5),
                                            (-.052, -h*.5), (-.026, -h), (.026, -h))], .019, night_copper, 5)
    commit("KeyChains", crease=.6)


# ------------------------------------------------------------- Flower boxes
def flower_box(index, paints):
    """Clamped to a balcony post; the foot of that post is the origin."""
    turn(O, Y, [(.10, .078), (.22, .078)], gold, 10)
    bar(v(0, .16, .085), (.10, .07, .06), gold)
    profile = [(.10, .035), (.285, .035), (.325, .225), (.345, .235), (.345, .275), (.095, .275), (.095, .235)]
    prism(profile, .75, enamel_oxide, O, Z, Y)
    tilt = v(0, .19, .04).normalized()
    for x in (-.245, 0, .245):
        out = X.cross(tilt)
        bar(v(x, .13, .306), (.2, .12, .02), gold, X, tilt)
        bar(v(x, .13, .306)+out*.004, (.172, .092, .02), bronze, X, tilt)
        disk(v(x, .13, .306)+out*.016, .026, .018, edge, out, 8)
    bar(v(0, .256, .22), (.765, .022, .26), gold)
    bar(v(0, .272, .22), (.70, .02, .20), soil)

    def leaf(at, out, size, paint):
        """A cupped leaf, folded along its rib."""
        side = out.cross(Y if abs(out.y) < .9 else X).normalized()
        up = side.cross(out).normalized()
        if up.z < 0 and up.y < 0:
            up = -up
        mid = at+out*size*.5
        tip = at+out*size-up*size*.22
        add([at, mid+side*size*.38+up*size*.12, tip, mid-side*size*.38+up*size*.12], [(0, 1, 2), (0, 2, 3)], paint)

    def blossom(at, facing, r, paint):
        u = facing.orthogonal().normalized()
        w = facing.cross(u)
        for k in range(5):
            ray = radial(tau*k/5+at.x*9, u, w)
            side = facing.cross(ray)
            add([at, at+ray*r*.7-side*r*.46+facing*r*.2, at+ray*r*1.05+facing*r*.1, at+ray*r*.7+side*r*.46+facing*r*.2],
                [(0, 1, 2), (0, 2, 3)], paint)
        rim = [at+radial(tau*k/4, u, w)*r*.27+facing*r*.12 for k in range(4)]
        add(rim+[at+facing*r*.34], [(k, (k+1) % 4, 4) for k in range(4)], petal_gold)

    seed = 40*index
    # A full mound of foliage, then flower heads carried just above it.
    for i in range(40):
        x = -.37+.74*(i+.5)/40
        t = chance(seed+i, 1)
        a = pi*(.02+.72*t)
        out = v(.5*(chance(seed+i, 2)-.5), sin(a), .9*cos(a)).normalized()
        root = v(x, .27, .20+.08*cos(a))
        reach = .06+.17*chance(seed+i, 3)*(1-.35*abs(x)/.37)
        leaf(root+out*reach, out, .155+.06*chance(seed+i, 4), leaf_green if i % 3 else leaf_dark)
    for i in range(12):
        x = -.34+.68*(i+.5)/12+.03*(chance(seed+i, 5)-.5)
        a = pi*(.10+.45*chance(seed+i*3, 6))
        out = v(.3*(chance(seed+i, 7)-.5), sin(a), cos(a)).normalized()
        at = v(x, .27, .23)+out*(.215+.07*chance(seed+i, 8))
        blossom(at, (out+Z*.5-Y*.15).normalized(), .068+.018*chance(seed+i, 9), paints[i % len(paints)])
    # Trailers spill over the front lip and hang below the ledge.
    for i in range(5):
        x = -.32+.64*i/4+.03*(chance(seed+i, 10)-.5)
        drop = .20+.24*chance(seed+i, 11)
        path = curve(v(x, .28, .30), v(x, .34, .40), v(x+.04, .2, .42), v(x+.05*(chance(seed+i, 12)-.5), .22-drop, .385), 5)
        for p, q in zip(path, path[1:]):
            fan([p-X*.007, p+X*.007, q+X*.006, q-X*.006], leaf_dark)
        for k in range(1, 6):
            side = 1 if k % 2 else -1
            leaf(path[k], v(side*.8, -.55, .35).normalized(), .085, leaf_green if (i+k) % 3 else leaf_dark)
        blossom(path[-1]+Z*.02, v(0, -.25, 1).normalized(), .055, paints[(i+1) % len(paints)])
    commit("FlowerBox%d" % index, crease=1.0)


def flowers():
    flower_box(0, [petal_pink, petal_white, petal_pink])
    flower_box(1, [petal_red, petal_gold, petal_red])
    flower_box(2, [petal_violet, petal_pink, petal_white])
    export("foundry_flower_boxes")


# ------------------------------------------------------------ Casting court
# The return path in quay.gd, corner by corner. Mouldings are mitred to it.
RETURN = [(-17.63, -11.46), (-17.63, -16.99), (-15.78, -20.15), (-12.611, -22.15), (-7.93, -22.15)]


def opening(half, sill, spring, count=16):
    """Jamb, arch and jamb, from the right foot to the left foot."""
    return [v(half, sill)]+[v(half*cos(pi*i/count), spring+half*sin(pi*i/count)) for i in range(count+1)]+[v(-half, sill)]


def furnace_window(half, sill, spring, back, front, tones, rows=4, cols=6):
    """Leaded lights set deep in a stone arch. back is the glass plane."""
    height = spring-sill
    for j in range(rows):
        for i in range(cols):
            x0, x1 = (-half+2*half*(i+k)/cols for k in (0, 1))
            y0, y1 = (sill+height*(j+k)/rows for k in (0, 1))
            fan([p+Z*back for p in rect(x0, x1, y0, y1)], tones[0] if j == 0 or (j == 1 and 0 < i < cols-1) else tones[1] if (i+j) % 3 else tones[2])
    wedges = 8
    for k, (r0, r1) in enumerate(((.0, .34), (.34, .70), (.70, 1.0))):
        for i in range(wedges):
            arc = [pi*(i+t/2)/wedges for t in range(3)]
            outer = [v(half*r1*cos(a), spring+half*r1*sin(a), back) for a in arc]
            inner = [v(half*r0*cos(a), spring+half*r0*sin(a), back) for a in reversed(arc)] if k else [v(0, spring, back)]
            fan(outer+inner, (tones[0], tones[1] if i % 2 else tones[2], tones[3] if i % 2 else tones[2])[k])
    lead = back+.025
    for i in range(1, cols):
        heavy = i == cols//2
        x = -half+2*half*i/cols
        cuboid(v(x, (sill+spring)*.5, lead), .06 if heavy else .032, height, .07 if heavy else .05, iron)
    for j in range(1, rows):
        cuboid(v(0, sill+height*j/rows, lead), half*2, .032, .045, iron)
    cuboid(v(0, spring, lead+.01), half*2, .075, .085, gold)
    for r in (.34, .70):
        hero.tube([v(half*r*cos(pi*i/12), spring+half*r*sin(pi*i/12), lead) for i in range(13)], .022, iron, 4)
    for i in range(1, wedges):
        ray = radial(pi*i/wedges)
        a, b = v(0, spring, lead)+ray*half*.34, v(0, spring, lead)+ray*half*.99
        strut(a, b, .03, .045, iron, Z)
    start = len(vertices)
    star(O, half*.2, 10)
    placed(start, v(0, spring+.05, lead+.03))
    # Heat-washed reveal, stone sill, quoined jambs and voussoirs.
    edge_line = opening(half, sill, spring)
    grid([[p+Z*front for p in edge_line], [p+Z*back for p in edge_line]], reveal)
    tube([p+Z*(front+.012) for p in edge_line], .028, gold, 6)
    bar(v(0, sill-.05, (back+front+.17)*.5), (half*2+.56, .13, front+.17-back), istrian)
    cuboid(v(0, sill-.135, front+.05), half*2+.4, .05, .12, istrian_shade)
    lift = front+.055
    quoins = max(4, round(height/.3))
    for side in (-1, 1):
        for j in range(quoins):
            y0, y1 = (sill+.015+(height-.015)*(j+k)/quoins for k in (.02, .98))
            wide = .27 if j % 2 else .20
            x = sorted((side*(half+.012), side*(half+wide)))
            block(rect(x[0], x[1], y0, y1), front-.03, lift, .012, istrian if j % 2 else court_brick_hot)
    stones = 13
    for i in range(stones):
        if i == stones//2:
            continue
        a0, a1 = pi*(i+.03)/stones, pi*(i+.97)/stones
        r0, r1 = half+.012, half+(.27 if i % 2 == 0 else .225)
        pts = [radial(a0)*r0, radial(a0)*r1, radial((a0+a1)*.5)*r1*1.004, radial(a1)*r1, radial(a1)*r0, radial((a0+a1)*.5)*r0*1.004]
        block([p+Y*spring for p in pts], front-.03, lift, .012, istrian if i % 2 == 0 else court_brick_hot)
    top = spring+half
    block([v(-.09, top-.03), v(.09, top-.03), v(.135, top+.31), v(-.135, top+.31)], front-.03, front+.11, .018, istrian)
    sphere(v(0, top+.16, front+.11), .055, gold, Z, .7, 12)


def bay(index):
    a, b = (v(*RETURN[index+k]) for k in (0, 1))
    width = (b-a).length

    def slope(i):
        if i < 1 or i > 3:
            return 0.0
        p, q, r = (v(*RETURN[i+k]) for k in (-1, 0, 1))
        s, t = (q-p).normalized(), (r-q).normalized()
        return tan((s.angle(t))*.5)

    free = (index == 0, index == 3)
    miter = (slope(index), slope(index+1))
    ends = [width*.5+(.071 if f else 0) for f in free]

    def course(profile, paint):
        """A moulding (z, y) over the whole bay, mitred into its neighbours."""
        area = sum(profile[i-1][1]*q[0]-q[1]*profile[i-1][0] for i, q in enumerate(profile))
        if area < 0:
            profile = profile[::-1]
        sweep([[v(side*(ends[k]-z*miter[k]), y, z) for z, y in profile] for k, side in ((0, -1), (1, 1))], paint)

    def wall(y0, y1, half, sill, spring, laid, stone, tones):
        # Mortar bed with a true arched opening.
        z = -.03
        def flat(x0, x1, low, high):
            fan([p+Z*z for p in rect(x0, x1, low, high)], court_mortar)
        flat(-ends[0], -half, y0, y1)
        flat(half, ends[1], y0, y1)
        flat(-half, half, y0, sill)
        line = opening(half, sill, spring)[1:-1]
        for p, q in zip(line, line[1:]):
            fan([v(q.x, q.y, z), v(p.x, p.y, z), v(p.x, y1, z), v(q.x, y1, z)], court_mortar)
        # Relief courses, cut back to the surround of the window.
        length, tall, gap = laid
        rows = round((y1-y0)/tall)
        tall = (y1-y0)/rows
        for j in range(rows):
            low, high = y0+tall*j+gap, y0+tall*(j+1)-gap
            clear = 0.0
            if high > sill-.18:
                clear = half+.19
                if low > spring:
                    rise = low-spring
                    clear = sqrt(max(0, (half+.25)**2-rise*rise))
            for left, right in ([(-ends[0]+.1, -clear), (clear, ends[1]-.1)] if clear > .05 else [(-ends[0]+.1, ends[1]-.1)]):
                x = left
                step = length*(.5 if j % 2 else 1.0)
                while x < right-.06:
                    stop = min(right, x+step)
                    if right-stop < .16:
                        stop = right
                    k = chance(int((x+20)*7)+j*31, index)
                    block(rect(x+gap, stop-gap, low, high), z, .012+.012*k, .022, stone[0] if k < .72 else stone[1])
                    x, step = stop, length
        furnace_window(half, sill, spring, -.27, 0, tones)

    wall(0, 3.66, 1.10, .53, 2.08, (.74, .335, .008), (court_plinth, court_plinth_pale), (pane_core, pane_hot, pane_mid, pane_deep))
    wall(3.80, 8.40, 1.05, 4.24, 5.70, (.64, .27, .008), (court_brick, court_brick_hot), (pane_core, pane_hot, pane_hot, pane_mid))
    # Plinth, balcony ledge and crowning string course.
    course([(-.05, -.03), (.20, -.03), (.20, .20), (.15, .26), (-.05, .28)], court_plinth)
    course([(.10, .255), (.175, .235), (.195, .262), (.175, .29), (.10, .30)], gold)
    course([(-.05, 3.62), (.74, 3.62), (.80, 3.67), (.82, 3.73), (.82, 3.80), (.80, 3.815), (-.05, 3.815)], istrian)
    course([(-.05, 3.55), (.62, 3.55), (.70, 3.625), (-.05, 3.625)], court_brick)
    course([(.79, 3.70), (.835, 3.71), (.85, 3.735), (.835, 3.76), (.79, 3.77)], gold)
    course([(-.05, 7.24), (.12, 7.24), (.16, 7.30), (.24, 7.36), (.28, 7.44), (.28, 7.52), (.22, 7.55), (-.05, 7.57)], istrian)
    course([(.20, 7.50), (.27, 7.53), (.28, 7.56), (.25, 7.585), (.18, 7.59)], gold)
    # Glazed roundels and corbels under the eaves.
    count = max(2, round((width-.9)/.62))
    for i in range(count):
        x = (i-(count-1)*.5)*.62
        turn(v(x, 7.93, 0), Z, [(0, .15), (.05, .15), (.07, .13), (.07, .105)], gold, 18)
        turn(v(x, 7.93, .02), Z, [(0, .11), (.03, .10), (.045, .06), (.05, .004)], (ruby, amber, jade)[i % 3], 14)
        for dx in (-.31, .31) if i == 0 else (.31,):
            block(rect(x+dx-.055, x+dx+.055, 7.62, 8.30), -.02, .14, .014, istrian)
    # Scrolled brackets carry the balcony between lamps and arch.
    for side in (-1, 1):
        prism([(-.02, 3.57), (.60, 3.57), (.58, 3.49), (.42, 3.42), (.27, 3.33), (.18, 3.18), (.13, 3.10), (.05, 3.07), (-.02, 3.09)],
              .13, istrian, v(side*1.12), Z, Y)
        disk(v(side*1.12, 3.47, .44), .05, .15, gold, X, 14)
        # Deco wall lantern on a brass bracket.
        lamp = v(side*1.41, 2.86, .22)
        turn(v(lamp.x, 2.86, -.02), Z, [(0, .10), (.03, .10), (.05, .075)], gold, 16)
        tube([v(lamp.x, 2.86, .02), v(lamp.x, 2.86, .13)], .025, gold, 8)
        turn(lamp, Y, [(-.40, .004), (-.385, .03), (-.355, .022), (-.33, .05), (-.29, .10), (-.265, .13), (-.235, .13)], gold, 16)
        turn(lamp, Y, [(-.24, .10), (-.21, .112), (.21, .112), (.24, .10)], light, 16)
        turn(lamp, Y, [(.235, .13), (.265, .13), (.29, .105), (.33, .07), (.345, .04), (.37, .045), (.40, .02), (.44, .004)], gold, 16)
        for k in range(4):
            ray = radial(tau*(k+.5)/4, X, Z)
            strut(lamp+ray*.116-Y*.24, lamp+ray*.116+Y*.24, .014, .014, bronze, ray)
        turn(lamp, Y, [(-.02, .118), (-.01, .124), (.01, .124), (.02, .118)], gold, 16)
    # Balcony rail, stopped at the mitre so neighbours meet in one line.
    z = .74
    left, right = -(ends[0]-z*miter[0]), ends[1]-z*miter[1]
    course([(z-.04, 4.63), (z-.05, 4.66), (z-.03, 4.69), (z+.03, 4.69), (z+.05, 4.66), (z+.04, 4.63)], gold)
    course([(z-.02, 3.90), (z-.02, 3.93), (z+.02, 3.93), (z+.02, 3.90)], bronze)
    course([(z-.015, 4.50), (z-.015, 4.52), (z+.015, 4.52), (z+.015, 4.50)], bronze)
    posts = 4 if width < 4.4 else 5 if width < 5 else 6
    posts += posts % 2
    for i in range(posts+1):
        x = left+.06+(right-left-.12)*i/posts
        turn(v(x, 3.81, z), Y, [(0, .06), (.05, .06), (.07, .036), (.70, .034), (.73, .05), (.81, .05)], jade, 10)
        turn(v(x, 4.69, z), Y, [(0, .035), (.045, .052), (.085, .045), (.11, .004)], gold, 10)
        if i == posts:
            break
        gap = (right-left-.12)/posts
        for k in range(1, 5):
            p = v(x+gap*k/5, 3.915, z)
            cuboid(p+Y*.3, .02, .6, .02, jade)
            cuboid(p+Y*.27, .045, .06, .045, gold)
    commit("CourtBay%d" % index, crease=.55)


def court():
    for index in range(4):
        bay(index)
    furnace_window(1.255, 0, 1.37, .03, .10, (pane_core, pane_hot, pane_hot, pane_mid), rows=3)
    commit("LodgeWindow", crease=.55)
    export("foundry_court_kit")


# --------------------------------------------------------------- Footbridge
def bridge():
    """Spans along X over the lagoon; the water lies at y = -1.78."""
    def deck(x):
        return 1.02+1.6*(1-min(1, x*x/38.1))

    def soffit(x):
        return -.872+2.88*sqrt(max(0, 1-(x/5.97)**2))

    xs = [-5.97*cos(pi*i/36) for i in range(37)]
    grid([[v(x, soffit(x), z) for x in xs] for z in (-1.46, 1.46)], istrian_shade)
    for side in (-1, 1):
        rows = [[v(x, soffit(x), side*1.46) for x in xs], [v(x, deck(x)-.1, side*1.46) for x in xs]]
        grid(rows if side > 0 else rows[::-1], brick_venice)
        # Cut arch stones with a carved keystone.
        count = 27
        for i in range(count):
            if i == count//2:
                continue
            a0, a1 = pi*(i+.03)/count, pi*(i+.97)/count
            r = .40 if i % 2 == 0 else .33
            pts = []
            for a, out in ((a0, 0), (a0, 1), (a1, 1), (a1, 0)):
                p = v(5.97*cos(a), -.872+2.88*sin(a))
                n = v(cos(a)/5.97, sin(a)/2.88).normalized()
                pts.append(p+n*(r*out-.03))
            start = len(vertices)
            block(pts, 1.40, 1.585, .022, istrian if i % 2 == 0 else istrian_shade)
            if side < 0:
                placed(start, O, pi, Y)
        start = len(vertices)
        block([v(-.17, 1.94), v(.17, 1.94), v(.25, 2.56), v(-.25, 2.56)], 1.40, 1.70, .03, istrian)
        star(v(0, 2.27, 1.70), .16, 10)
        if side < 0:
            placed(start, O, pi, Y)
        # String course and handrail follow the rise of the deck.
        path = [-6.15+12.3*i/32 for i in range(33)]
        def along(profile, paint):
            line = [(z*side, y) for z, y in profile]
            if side < 0:
                line.reverse()
            sweep([[v(x, deck(x)+y, z) for z, y in reversed(line)] for x in path], paint)
        along([(1.40, -.16), (1.62, -.16), (1.70, -.09), (1.70, .0), (1.66, .03), (1.40, .03)], istrian)
        along([(1.42, .64), (1.46, .60), (1.60, .60), (1.64, .64), (1.65, .70), (1.61, .76), (1.45, .76), (1.41, .70)], istrian)
        for x in (-6.0, -4.0, -2.0, 0, 2.0, 4.0, 6.0):
            y = deck(x)
            bar(v(x, y+.38, side*1.53), (.27, .86, .27), istrian)
            bar(v(x, y+.84, side*1.53), (.35, .08, .35), istrian_shade)
            block_at = len(vertices)
            block(rect(-.08, .08, -.22, .22), 0, .02, .012, brick_venice)
            placed(block_at, v(x, y+.35, side*1.665), 0 if side > 0 else pi, Y)
            ball(v(x, y+.95, side*1.53), .085, gold if x == 0 else istrian, 10)
        for k in range(6):
            for i in range(6):
                x = -6.0+2*k+.30+1.4*i/5
                turn(v(x, deck(x)+.02, side*1.53), Y, [(0, .06), (.08, .055), (.24, .07), (.43, .032), (.60, .055)],
                     istrian, 6)
    grid([[v(x, deck(x)+.02, z) for x in path] for z in (1.45, -1.45)], istrian_shade)

    # End piers: rusticated blocks, moulded cap, railing and four lanterns.
    def box_rows(cx, rows, paint):
        sweep([[v(cx+hx, y, -hz), v(cx-hx, y, -hz), v(cx-hx, y, hz), v(cx+hx, y, hz)] for hx, hz, y in rows], paint)
    for end in (-1, 1):
        cx = end*7.32
        box_rows(cx, [(1.58, 1.68, -2.6), (1.58, 1.68, .82)], brick_venice)
        box_rows(cx, [(1.76, 1.86, -2.6), (1.76, 1.86, -1.55), (1.66, 1.76, -1.40), (1.55, 1.65, -1.38)], bridge_dark)
        box_rows(cx, [(1.55, 1.65, .72), (1.64, 1.74, .74), (1.68, 1.78, .82), (1.77, 1.87, .92), (1.77, 1.87, 1.01), (1.73, 1.83, 1.04)], istrian)
        for side in (-1, 1):
            faces = len(vertices)
            rows = 5
            for j in range(rows):
                low = -1.36+j*.416
                cuts = [-1.60, -.9, -.32, .32, .9, 1.60] if j % 2 else [-1.60, -1.1, -.55, 0, .55, 1.1, 1.60]
                for x0, x1 in zip(cuts, cuts[1:]):
                    if j in (1, 2, 3) and x1 > -.6 and x0 < .6:
                        continue
                    corner = x0 < -1.5 or x1 > 1.5
                    block(rect(x0+.012, x1-.012, low+.012, low+.404), 1.66, 1.735 if corner else 1.71, .025, istrian if corner else brick_venice)
            c = v(0, -.32, 1.69)
            block(rect(-.60, .60, -.94, .30), 1.66, 1.73, .02, istrian_shade)
            disk(c+Z*.045, .46, .06, istrian, Z, 32)
            ring(c+Z*.075, .43, .03, gold, Z, 32)
            disk(c+Z*.07, .38, .03, verdigris, Z, 32)
            star(c+Z*.085, .34, 12)
            placed(faces, v(cx), 0 if side > 0 else pi, Y)
            # Water face quoins toward the channel.
            for j in range(rows):
                low = -1.36+j*.416
                deep = .55 if j % 2 else .8
                cuboid(v(cx-end*1.59, low+.21, side*(1.68-deep*.5)), .07, .39, deep, istrian)
            z = side*1.60
            inner, outer = cx-end*1.25, cx+end*1.55
            bar(v((inner+outer)*.5, 1.70, z), (abs(outer-inner), .13, .22), istrian)
            for x in (cx, outer):
                bar(v(x, 1.42, z), (.34, .82, .34), istrian)
                bar(v(x, 1.84, z), (.42, .09, .42), istrian_shade)
            for i in range(10):
                x = inner+(outer-inner)*(i+.5)/10
                if min(abs(x-cx), abs(x-outer)) > .2:
                    turn(v(x, 1.03, z), Y, [(0, .06), (.08, .055), (.24, .07), (.43, .032), (.62, .055)], istrian, 6)
            ball(v(outer, 1.95, z), .10, istrian, 10)
            foot = v(cx, 1.88, z)
            turn(foot, Y, [(0, .13), (.06, .13), (.10, .07), (.16, .085), (.22, .05), (.95, .04), (1.0, .075), (1.05, .04), (1.10, .12),
                           (1.14, .17), (1.17, .17)], iron, 12)
            turn(foot, Y, [(1.16, .12), (1.62, .20)], light, 6)
            for k in range(6):
                ray = radial(tau*k/6+foot_phase(), X, Z)
                strut(foot+Y*1.15+ray*.135, foot+Y*1.63+ray*.215, .022, .022, iron, ray)
            turn(foot, Y, [(1.60, .25), (1.635, .26), (1.68, .20), (1.82, .09), (1.86, .05)], verdigris, 6)
            turn(foot, Y, [(1.84, .03), (1.88, .055), (1.93, .03), (2.02, .004)], gold, 10)
    commit("CanalFootbridge", crease=.55)
    export("foundry_footbridge")


def foot_phase():
    """Angle in the (X, Z) plane of the first ray turn() uses about +Y."""
    u = Y.orthogonal().normalized()
    return atan2(u.z, u.x)


# ----------------------------------------------------------------- Flywheel
def flywheel():
    """Turns in XY about its own origin. Nothing passes 4.1 m."""
    hall = {name: material(name, "ffffff", .1, .4) for name in ("Iron", "Alloy", "Lens", "Smelter", "Enamel", "Ivory")}
    dark, brass, lens, hot, enamel, pale = hall.values()
    # Cast rim with stepped flanges. The dressed face looks into the hall.
    turn(O, Z, [(-.16, 3.18), (-.24, 3.22), (-.25, 3.30), (-.20, 3.34), (-.20, 3.58), (-.25, 3.62), (-.25, 3.70), (-.20, 3.735),
                (.20, 3.735), (.25, 3.70), (.25, 3.62), (.20, 3.58), (.20, 3.34), (.25, 3.30), (.24, 3.22), (.16, 3.18)], dark, 96, True)
    for r in (3.655, 3.27):
        ring(Z*.25, r, .032, brass, Z, 96)
    ring(Z*.205, 3.355, .02, lens, Z, 96)
    # Gear teeth: true flanks, rounded crests, on one continuous band.
    teeth = 48
    outline = []
    for i in range(teeth):
        for t, r in ((-.33, 3.745), (-.235, 3.81), (-.125, 4.05), (.125, 4.05), (.235, 3.81), (.33, 3.745)):
            outline.append((radial(tau*(i+t)/teeth), r))
    sweep([[ray*(3.71 if inner else r-c)+Z*z for ray, r in outline] for z, c, inner in
           ((-.14, .03, False), (-.14, 0, True), (.17, 0, True), (.17, .035, False), (.13, 0, False), (-.10, 0, False))[::-1]], brass, True)
    # Rim bolts: washer and hexagon.
    for i in range(32):
        at = radial(tau*(i+.5)/32)*3.465
        turn(at+Z*.19, Z, [(0, .078), (.03, .076), (.034, .05)], brass, 9)
        turn(at+Z*.21, Z, [(0, .05), (.06, .042)], pale, 6)
    # Eight cast arms: an oval web between ribs, swelling into both joints.
    for i in range(8):
        ray, side = radial(tau*i/8), radial(tau*i/8+pi*.5)
        rows = []
        for r, w, d in ((.74, .40, .30), (.90, .30, .245), (1.10, .24, .205), (2.75, .18, .14),
                        (2.96, .21, .14), (3.10, .29, .15), (3.22, .42, .16)):
            rows.append([ray*r+side*w*cos(-tau*k/12)+Z*d*sin(-tau*k/12) for k in range(12)])
        # Rows advance outward, so the section must turn about the arm.
        sweep([row[::-1] if side.cross(Z).dot(ray) < 0 else row for row in (r[:] for r in rows)], enamel)
        for z in (-1, 1):
            strut(ray*1.12+Z*z*.19, ray*2.72+Z*z*.145, .13, .05, brass, Z)
            strut(ray*1.2+Z*z*.216, ray*2.64+Z*z*.172, .055, .025, lens if z > 0 else brass, Z)
        for r in (1.02, 2.88):
            turn(ray*r+Z*.13, Z, [(0, .10), (.075 if r < 2 else .035, .10), (.10 if r < 2 else .055, .07), (.115 if r < 2 else .07, .004)], brass, 16)
    # Turned hub over the bearing shaft.
    turn(O, Z, [(-.50, .60), (-.50, .72), (-.44, .80), (-.30, .82), (-.24, .92), (.22, .92), (.27, .88), (.30, .80), (.42, .77), (.46, .72)], dark, 56)
    ring(Z*.255, .905, .03, brass, Z, 56)
    turn(O, Z, [(.40, .78), (.45, .785), (.49, .74), (.50, .69), (.48, .64)], brass, 56)
    turn(O, Z, [(.44, .66), (.485, .66), (.485, .42), (.50, .40)], enamel, 56)
    ring(Z*.488, .645, .022, lens, Z, 56)
    turn(O, Z, [(.46, .42), (.53, .42), (.56, .39), (.565, .34), (.55, .31)], brass, 48)
    for i in range(12):
        at = radial(tau*(i+.5)/12)*.54
        turn(at+Z*.48, Z, [(0, .05), (.05, .05), (.062, .036), (.066, .004)], pale, 6)
    # Sun cap: facets fold up from a domed boss.
    turn(O, Z, [(.50, .32), (.555, .31), (.56, .004)], dark, 40)
    for i in range(16):
        ray, side = radial(tau*i/16), radial(tau*i/16+pi*.5)
        tip = Z*.565+ray*(.30 if i % 2 == 0 else .235)
        base, ridge = Z*.562+ray*.12, Z*.60+ray*.14
        for s, paint in ((-1, pale), (1, brass)):
            pts = [base+side*s*.03, tip, ridge]
            fan(pts if s < 0 else pts[::-1], paint)
    turn(O, Z, [(.55, .14), (.60, .135), (.63, .10), (.645, .004)], brass, 32)
    commit("Flywheel", crease=.6)
    stash = hero.OUT
    with tempfile.TemporaryDirectory() as folder:
        hero.OUT = Path(folder)
        export("Flywheel")
        hero.OUT = stash
        splice(HALL, Path(folder)/"Flywheel.glb", "Flywheel")


def read_glb(path):
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    start = 20+size
    length = struct.unpack_from("<I", raw, start)[0]
    return json.loads(raw[20:20+size]), bytearray(raw[start+8:start+8+length])


def splice(hall, source, title):
    """Swap one node's mesh. All other JSON entries and bytes stay as they are."""
    doc, data = read_glb(hall)
    new, extra = read_glb(source)
    node = next(n for n in doc["nodes"] if n.get("name") == title)
    old = doc["meshes"][node["mesh"]]
    paints = {m["name"]: i for i, m in enumerate(doc["materials"])}
    # Drop the replaced mesh's own accessors, buffer views and bytes.
    used = lambda mesh: {k for p in mesh["primitives"] for k in [p["indices"], *p["attributes"].values()]}
    mine = used(old)
    assert not mine & set().union(*(used(m) for m in doc["meshes"] if m is not old))
    kept_a = [i for i in range(len(doc["accessors"])) if i not in mine]
    kept_v = sorted({doc["accessors"][i]["bufferView"] for i in kept_a})
    blob, views, accessors, view_at, accessor_at = bytearray(), [], [], {}, {}

    def take(origin, buffer, index, views_done):
        view = dict(origin["bufferViews"][index])
        blob.extend(b"\0"*(-len(blob) % 4))
        first = view.get("byteOffset", 0)
        views_done[index] = len(views)
        chunk = buffer[first:first+view["byteLength"]]
        view["byteOffset"] = len(blob)
        blob.extend(chunk)
        views.append(view)

    for i in kept_v:
        take(doc, data, i, view_at)
    for i in kept_a:
        accessor_at[i] = len(accessors)
        accessors.append({**doc["accessors"][i], "bufferView": view_at[doc["accessors"][i]["bufferView"]]})
    for mesh in doc["meshes"]:
        if mesh is not old:
            for p in mesh["primitives"]:
                p["indices"] = accessor_at[p["indices"]]
                p["attributes"] = {k: accessor_at[i] for k, i in p["attributes"].items()}
    fresh = {}
    primitives = []
    for p in new["meshes"][0]["primitives"]:
        def move(i):
            a = new["accessors"][i]
            if a["bufferView"] not in fresh:
                take(new, extra, a["bufferView"], fresh)
            accessors.append({**a, "bufferView": fresh[a["bufferView"]]})
            return len(accessors)-1
        primitives.append({"attributes": {k: move(i) for k, i in p["attributes"].items()}, "indices": move(p["indices"]),
                           "material": paints[new["materials"][p["material"]]["name"]]})
    old["primitives"] = primitives
    doc["accessors"], doc["bufferViews"] = accessors, views
    blob.extend(b"\0"*(-len(blob) % 4))
    doc["buffers"][0]["byteLength"] = len(blob)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" "*(-len(text) % 4)
    hall.write_bytes(struct.pack("<4sII", b"glTF", 2, 28+len(text)+len(blob))+struct.pack("<I4s", len(text), b"JSON")+text
                     + struct.pack("<I4s", len(blob), b"BIN\0")+blob)


# ------------------------------------------------------------------ Beacon
def beacon():
    """Sunfire brazier. The bowl is centred 3.45 m above the foot."""
    turn(O, Y, [(0, .52), (.05, .55), (.13, .55), (.17, .50), (.20, .42)], ink, 32)
    turn(O, Y, [(.155, .49), (.18, .515), (.205, .49)], gold, 32)
    turn(O, Y, [(.18, .42), (.25, .40), (.33, .33), (.42, .25), (.52, .21), (.60, .20)], jade, 32)
    for i in range(4):
        # Claw feet lock the pedestal to the deck.
        ray = radial(tau*(i+.5)/4, X, Z)
        side = ray.cross(Y)
        prism([(.24, .20), (.62, 0), (.70, 0), (.70, .07), (.60, .16), (.46, .30), (.33, .52), (.24, .60)], .11, gold, O, ray, Y)
        turn(ray*.66+Y*.0-side*.07, side, [(0, .05), (.14, .05)], edge, 12)
    turn(O, Y, [(.58, .22), (.61, .26), (.67, .26), (.70, .22)], gold, 28)
    # Fluted iron column.
    rows = []
    for h, r in ((.68, .205), (.75, .19), (1.6, .175), (2.45, .165), (2.52, .18)):
        rows.append([Y*h+radial(-tau*k/60, X, Z)*(r-(.02 if k % 5 in (2, 3) else 0)) for k in range(60)])
    sweep(rows, copper)
    for h in (1.22, 1.95):
        turn(O, Y, [(h-.07, .19), (h-.055, .22), (h+.055, .22), (h+.07, .19)], iron, 28)
        turn(O, Y, [(h-.02, .218), (h-.01, .235), (h+.01, .235), (h+.02, .218)], gold, 28)
        for i in range(8):
            rivets([Y*(h+dy)+radial(tau*i/8, X, Z)*.218 for dy in (-.04, .04)], radial(tau*i/8, X, Z), .014)
    c = v(0, 1.585, .17)
    disk(c, .15, .06, gold, Z, 28)
    disk(c+Z*.025, .13, .03, ink, Z, 28)
    star(c+Z*.04, .12, 12)
    # Capital, banded bowl, air vents and coals.
    turn(O, Y, [(2.48, .20), (2.52, .25), (2.58, .25), (2.62, .20), (2.70, .17), (2.80, .19), (2.88, .27), (2.92, .28), (2.95, .24)], gold, 32)
    turn(O, Y, [(2.92, .20), (2.98, .32), (3.08, .47), (3.20, .59), (3.35, .675), (3.52, .715), (3.62, .72), (3.62, .655), (3.48, .62), (3.44, .004)], iron, 48)
    turn(O, Y, [(3.13, .555), (3.15, .575), (3.20, .612), (3.22, .60)], gold, 48)
    turn(O, Y, [(3.57, .72), (3.60, .765), (3.66, .782), (3.705, .765), (3.715, .72), (3.69, .675), (3.60, .655)], gold, 48)
    for i in range(12):
        ray = radial(tau*(i+.5)/12, X, Z)
        side = ray.cross(Y)
        strut(ray*.622+Y*3.24, ray*.70+Y*3.50, .16, .03, bronze, ray)
        strut(ray*.640+Y*3.27, ray*.703+Y*3.475, .055, .034, ink, ray)
        rib = radial(tau*i/12, X, Z)
        tube([rib*.30+Y*2.95, rib*.485+Y*3.08, rib*.605+Y*3.20, rib*.69+Y*3.35, rib*.73+Y*3.52, rib*.735+Y*3.60], .018, gold, 6)
        turn(rib*.75+Y*3.69, Y, [(0, .034), (.03, .036), (.045, .018), (.11, .004)], edge, 8)
    for i in range(19):
        r = .09+.46*sqrt(i/19)
        a = i*2.4
        ball(v(r*cos(a), 3.49+.05*chance(i, 1)+.06*(1-r/.55), r*sin(a)), .085+.03*chance(i, 2), iron if i % 3 else enamel_oxide, 7, .8)
    commit("SunfireBeacon", crease=.6)
    export("foundry_beacon")


DETAIL = dict(consoles=.7, key=.62, court=.6, bridge=.6, flywheel=.7, beacon=.7)
BUILDERS = (consoles, key, flowers, court, bridge, flywheel, beacon)

if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    wanted = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    for build in BUILDERS:
        if not wanted or build.__name__ in wanted:
            detail = DETAIL.get(build.__name__, 1.0)
            build()
            print("BUILT", build.__name__, flush=True)
