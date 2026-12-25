"""Second-wave scenery for the Foundry, Orbital, Express and Aurora venues.

Run with Blender --background --factory-startup --python this_file.py.
Everything is authored in Godot metres (+Y up, +Z front). Mesh and export
helpers come from the first-wave generator, which only builds when run itself.
Re-running that older script would restore its shuttle and glacier arch, so
run this one after it.
"""
import sys
from math import atan2, cos, sin, pi, sqrt, tau
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
from hero_foundry_orbital_aurora import (
    O, X, Y, Z, v, add, commit, export, radial, sweep, turn, disk, rod, ring,
    sphere, bar, strut, grid, tube, ball, curve, rough, chance, material,
    clear_glass, gold, edge, copper, ink, jade, steel, cream, fire, light,
    aqua, ruby, basalt, molten, pour, marble, glow_low, glow_mid, g_aqua,
    g_rose, g_indigo, g_honey, velvet, coral, thruster, turf, bloom,
    bloom_deep, bloom_pale, wine, walnut, leather)

# Venice and the glassworks.
lacquer = material("Gondola lacquer", "171220", .42, .17, .06)
hull_accent = material("Hull accent", "a81c4c", .3, .25, .2)
plank = material("Gondola plank", "5a2f24", .1, .55, .1)
ferro_steel = material("Ferro steel", "d3dcea", .8, .2, .16)
stucco = material("Stucco", "e9a679", .0, .85, .2)
stucco_shade = material("Stucco shadow", "8a5458", .0, .85, .16)
istrian = material("Istrian stone", "f6e2c2", .05, .6, .19)
istrian_shade = material("Stone shadow", "b99a8c", .05, .7, .13)
shutter = material("Shutter teal", "1f6e68", .1, .55, .16)
tile_red = material("Terracotta tile", "c4502f", .05, .72, .15)
tile_dark = material("Terracotta shadow", "8c3427", .05, .75, .12)
pane_warm = material("Palazzo lamplight", "ffb95a", .0, .4, 1.2)
pane_dim = material("Palazzo evening pane", "3d5f8c", .3, .18, .28)
brick_venice = material("Campanile brick", "b4553d", .0, .85, .15)
brick_venice_dark = material("Campanile mortar", "803a33", .0, .88, .12)
verdigris = material("Spire verdigris", "3f8f86", .45, .34, .18)
crag = material("Volcano crag", "4d3a5c", .0, .9, .2)
crag_light = material("Volcano ash face", "73537a", .0, .9, .2)
crag_warm = material("Volcano cinder", "8d3b42", .0, .85, .22)
crag_dark = material("Volcano scorch", "2a1d30", .0, .92, .12)
bridge_stone = material("Viaduct stone", "7a6178", .0, .82, .17)
bridge_pale = material("Viaduct voussoir", "e3a579", .0, .75, .19)
bridge_dark = material("Viaduct plinth", "4c3c5c", .0, .88, .12)
kiln_red = material("Kiln brick", "b9503a", .0, .78, .12)
kiln_orange = material("Kiln brick hot", "d26a45", .0, .76, .14)
kiln_deep = material("Kiln brick deep", "8f3a31", .0, .8, .1)
kiln_mortar = material("Kiln mortar", "4a2830", .0, .92, .05)
iron = material("Kiln iron", "3a3f55", .65, .38, .07)
brass = material("Console brass", "d99a3a", .68, .27, .14)
enamel_teal = material("Console enamel", "145c62", .3, .2, .13)
enamel_oxide = material("Console oxide", "7a2c30", .28, .24, .12)
mahogany = material("Signal mahogany", "6e2a1c", .15, .3, .1)
mahogany_dark = material("Signal mahogany shadow", "431710", .15, .36, .07)

# Sky garden and express platforms.
slate = material("Lotus slate", "2c3458", .25, .5, .1)
lotus_leaf = material("Lotus pad", "2f7f74", .0, .6, .2)
iron_green = material("Bench iron", "17504c", .55, .33, .12)
leaf_green = material("Alpine leaf", "4f9a52", .0, .7, .2)
leaf_dark = material("Alpine leaf shade", "2d6b4c", .0, .75, .16)
petal_pink = material("Pansy rose", "fb5796", .0, .6, .45)
petal_gold = material("Pansy gold", "ffd072", .0, .6, .45)
petal_violet = material("Pansy violet", "c99cff", .0, .6, .45)

# Aurora.
chalet_timber = material("Chalet timber", "7a3f38", .0, .78, .2)
chalet_dark = material("Chalet beam", "3b2130", .0, .82, .12)
chalet_stone = material("Chalet footing", "3a4a78", .0, .85, .12)
snow = material("Settled snow", "d6e8ff", .0, .7, .34)
snow_shade = material("Snow shadow", "86a6e0", .0, .75, .24)
window_gold = material("Chalet lamplight", "ffc25a", .0, .4, 2.0)
pine_deep = material("Polar pine", "103a44", .0, .88, .17)
pine_mid = material("Polar pine tip", "1f5a5e", .0, .86, .2)
haze = clear_glass("Chimney haze", "b8c8f0", .28, .4)
ice_clear = clear_glass("Faceted ice", "62cdf0", .88, .24)
ice_deep = clear_glass("Deep glacier", "3a98dc", .95, .2)
ice_bright = clear_glass("Ice crest", "a6e8fb", .92, .34)
palace_brass = material("Palace brass", "ffcc6c", .62, .26, .3)
palace_stone = material("Palace limestone", "c8d4f4", .1, .55, .14)
palace_slate = material("Palace slate", "244077", .3, .42, .14)


def box(c, w, h, d, paint, u=X, up=Y):
    """Chamfered box by full dimensions: w along u, h along up."""
    bar(c, (w, h, d), paint, u, up)


def cuboid(c, w, h, d, paint, u=X, up=Y):
    """Sharp eight-vertex block, for the many small stones and bricks."""
    n = u.cross(up)
    pts = [c+u*w*.5*i+up*h*.5*j+n*d*.5*k for k in (-1, 1) for j in (-1, 1) for i in (-1, 1)]
    add(pts, [(4, 5, 7, 6), (1, 0, 2, 3), (5, 1, 3, 7), (0, 4, 6, 2), (6, 7, 3, 2), (0, 1, 5, 4)], paint)


def fan(points, paint):
    add(points, [tuple(range(len(points)))], paint)


def prism(profile, depth, paint, origin=O, u=X, up=Y):
    """Extrude a counterclockwise (u, up) outline symmetrically along u x up."""
    n = u.cross(up)
    rows = [[origin+u*a+up*b+n*s*depth*.5 for a, b in profile] for s in (-1, 1)]
    sweep(rows, paint)


def arch_path(half, spring, pointed=0.0, count=9):
    """Points of an arch head from +half to -half, optionally drawn to a point."""
    pts = []
    for i in range(count*2+1):
        a = pi*i/(count*2)
        x = half*cos(a)
        y = spring+half*sin(a)+pointed*half*max(0, 1-abs(x)/half)**1.6
        pts.append(v(x, y, 0))
    return pts


# ---------------------------------------------------------------- Gondola
def gondola():
    """Black lacquer gondola: bow toward +Z, waterline near y=0."""
    stations = 40

    def shape(t):
        full = max(0.0, 1-abs(t)**2.35)
        beam = .025+.55*full**.72
        sheer = .34+.54*abs(t)**4.2+(.2*t**8 if t > 0 else .3*t**8)
        keel = -.25+.93*abs(t)**6.5
        skew = .055*(1-t*t)
        return beam, sheer, keel, skew

    def row(t, inset=0.0):
        beam, sheer, keel, skew = shape(t)
        z = t*2.86
        pts = []
        for i in range(13):
            s = -1+i/6
            a = abs(s)*pi*.5
            side = -1 if s < 0 else 1
            x = side*max(0, beam-inset)*sin(a)**.55+skew
            y = keel+(sheer-keel)*(1-cos(a)**.8)+inset*cos(a)
            pts.append(v(x, y, z))
        return pts

    ts = [-1+2*j/stations for j in range(stations+1)]
    outer = [row(t) for t in ts]
    grid([list(reversed(r)) for r in outer], lacquer)
    inner = [row(t, .055) for t in ts[2:-2]]
    grid(inner, plank)
    for i in (0, 12):
        tube([r[i] for r in outer], .042, gold, 8)
        tube([r[i].lerp(r[6], .13)+X*(-.012 if i == 0 else .012) for r in outer[1:-1]], .02, gold, 6)
        band = [[r[i].lerp(r[6], f)+X*(-.014 if i == 0 else .014) for f in (.04, .11)] for r in outer[3:-3]]
        grid(band if i == 12 else [list(reversed(q)) for q in band], hull_accent)
    # Carved decks over both ends, each with a pair of gilt scrolls.
    for lo, hi in ((-.96, -.55), (.55, .96)):
        sheet = []
        for k in range(9):
            t = lo+(hi-lo)*k/8
            beam, sheer, keel, skew = shape(t)
            sheet.append([v(skew+(beam-.03)*s, sheer+.035*(1-s*s), t*2.86) for s in (-1, -.5, 0, .5, 1)])
        grid(sheet, lacquer)
        fan_root = sheet[0 if lo > 0 else -1]
        tube(fan_root, .026, gold, 8)
        for side in (-1, 1):
            start = fan_root[2]+Y*.045
            sign = 1 if lo > 0 else -1
            tube(curve(start, start+v(side*.28, .02, sign*.1), start+v(side*.3, .03, sign*.55),
                       start+v(side*.06, .03, sign*.62), 14), lambda f: .022-.015*f, gold, 6)
    # Poltrona with a curved crimson back, plus two cushioned thwarts.
    for z, width, depth in ((-.72, .82, .5), (.28, .7, .3), (.95, .56, .26)):
        box(v(.04, .22, z), width, .2, depth, lacquer)
        box(v(.04, .355, z), width-.08, .11, depth-.04, velvet)
        box(v(.04, .418, z), width-.3, .035, depth-.2, velvet)
        for side in (-1, 1):
            tube([v(.04+side*(width*.5-.04), .39, z-depth*.5+.05), v(.04+side*(width*.5-.04), .39, z+depth*.5-.05)],
                 .022, gold, 6)
    back = [[v(.04+.46*sin(a), y+.09*cos(a)*(y > .5), -1.0-.1*cos(a)) for y in (.36, .5, .64, .78)]
            for a in [-1.15+2.3*i/12 for i in range(13)]]
    grid(back, velvet)
    grid([[p-Z*.07 for p in reversed(r)] for r in back], lacquer)
    tube([r[-1]-Z*.035 for r in back], .045, gold, 8)
    for i in range(1, 12, 2):
        ball(back[i][1]+Z*.02, .018, gold, 6)
    # Ferro: an S shaped steel blade, six forward teeth and one aft.
    stem = curve(v(.0, .46, 2.74), v(.0, .9, 3.12), v(.0, 1.05, 2.76), v(.0, 1.62, 2.93), 22)
    rows = [[p+v(sx, 0, sz) for sx, sz in ((-.028, -.055), (.028, -.055), (.028, .055), (-.028, .055))] for p in stem]
    sweep(rows, ferro_steel)
    for i in range(6):
        p = stem[4+i*2+i//3]
        box(p+v(0, 0, .17), .044, .046, .26, ferro_steel)
    box(stem[11]-v(0, 0, .16), .044, .05, .24, ferro_steel)
    crown = [v(0, 1.57, 2.9), v(0, 1.79, 2.89), v(0, 1.9, 3.05), v(0, 1.82, 3.21), v(0, 1.62, 3.18)]
    tube(crown, lambda f: .085-.05*f, ferro_steel, 10)
    # Stern risso, a gilded curl above the steersman's deck.
    tube([v(0, 1.02, -2.82)]+[v(0, 1.33+.19*sin(a), -2.83+.17*cos(a)) for a in [-1.5+.42*i for i in range(12)]],
         lambda f: .06-.038*f, gold, 10)
    # Walnut forcola with its brass oarlock, and the oar at rest in the water.
    fork = curve(v(.43, .36, -1.5), v(.55, .72, -1.62), v(.34, .8, -1.3), v(.6, 1.04, -1.42), 14)
    tube(fork, lambda f: .075-.035*sin(pi*f), leather, 8)
    tube(curve(v(.5, .78, -1.45), v(.66, .8, -1.38), v(.68, .92, -1.3), v(.6, .95, -1.28), 10), .03, leather, 8)
    ring(fork[-1], .055, .018, gold, Y, 20)
    disk(v(.43, .42, -1.5), .09, .06, gold)
    rod(v(.3, 1.14, -1.02), v(1.2, .03, -2.27), .028, leather, 8)
    strut(v(1.12, .13, -2.16), v(1.5, -.34, -2.69), .17, .026, leather, v(.8, .3, .3))
    # Lantern on the fore deck.
    foot = v(.05, .66, 1.95)
    rod(foot-Y*.2, foot+Y*.34, .026, gold, 8)
    disk(foot+Y*.35, .1, .035, gold)
    turn(foot, Y, [(.37, .055), (.45, .09), (.57, .085)], light, 6)
    for i in range(6):
        ray = radial(tau*i/6, Z, X)
        rod(foot+Y*.37+ray*.066, foot+Y*.57+ray*.096, .009, gold, 4)
    turn(foot, Y, [(.57, .12), (.63, .08), (.69, .025), (.74, .012)], gold, 12)
    commit("Gondola", crease=.8)
    export("foundry_gondola")


# ------------------------------------------------------- Palazzi, campanile
def window(x, y, z, half, height, pointed, lit, shutters=False, sill=True):
    """A framed arched light standing proud of the wall plane at z."""
    spring = y+height-half*(1+pointed*.55)
    head = [v(x+p.x, p.y, z+.035) for p in arch_path(half, spring, pointed, 6)]
    outline = [v(x-half, y, z+.035), v(x+half, y, z+.035)]+head
    fan(outline, pane_warm if lit else pane_dim)
    frame = [v(x+half, y, z+.08)]+[p+Z*.045 for p in head]+[v(x-half, y, z+.08)]
    tube(frame, .052, istrian, 6)
    cuboid(v(x, (y+spring+half*.6)*.5, z+.07), .032, spring-y+half*.6, .04, istrian_shade)
    cuboid(v(x, spring, z+.07), half*2, .034, .04, istrian_shade)
    top = max(p.y for p in head)
    ball(v(x, top+.085, z+.085), .052, istrian, 6)
    if sill:
        cuboid(v(x, y-.05, z+.09), half*2+.22, .09, .2, istrian)
    if shutters:
        for side in (-1, 1):
            cx = x+side*(half+.175)
            h = spring-y
            cuboid(v(cx, y+h*.5, z+.035), .25, h, .035, stucco_shade)
            for sx in (-.112, .112):
                cuboid(v(cx+sx, y+h*.5, z+.072), .03, h, .045, shutter)
            for k in range(8):
                cuboid(v(cx, y+h*(k+.5)/8, z+.07), .2, h/8*.62, .026, shutter,
                       up=v(0, 1, .42).normalized())


def balcony(x, y, z, width, deep=.42):
    cuboid(v(x, y, z+deep*.5), width+.12, .1, deep+.04, istrian)
    cuboid(v(x, y-.075, z+deep*.45), width, .055, deep*.86, istrian_shade)
    count = max(2, round(width/1.1)+1)
    for i in range(count):
        cx = x-width*.42+width*.84*i/(count-1)
        prism([(0, -.08), (deep*.78, -.08), (deep*.55, -.2), (.16, -.24), (.07, -.4), (0, -.42)],
              .12, istrian, v(cx, y, z), Z, Y)
    posts = max(3, round(width/.24))
    for i in range(posts+1):
        px = x-width*.5+width*i/posts
        turn(v(px, y+.05, z+deep-.05), Y, [(0, .034), (.07, .026), (.18, .052), (.3, .022), (.41, .032)], istrian, 8)
    cuboid(v(x, y+.49, z+deep-.05), width+.1, .085, .11, istrian)
    for side in (-1, 1):
        cuboid(v(x+side*width*.5, y+.49, z+deep*.5), .085, .085, deep, istrian)
        cuboid(v(x+side*width*.5, y+.27, z+deep-.05), .11, .5, .11, istrian)


def tiled_roof(width, depth, eave):
    """Hipped terracotta roof with barrel tiles running down every slope."""
    hw, hd = width*.5+.22, depth*.5+.24
    ridge_half = max(.3, hw-hd*.9)
    peak = eave+.92
    a, b, c, d = v(-hw, eave, hd), v(hw, eave, hd), v(hw, eave, -hd), v(-hw, eave, -hd)
    e, f = v(-ridge_half, peak, 0), v(ridge_half, peak, 0)
    fan([a, b, f, e], tile_dark)
    fan([c, d, e, f], tile_dark)
    fan([b, c, f], tile_dark)
    fan([d, a, e], tile_dark)
    fan([a, d, c, b], istrian_shade)
    for low0, low1, high0, high1 in ((a, b, e, f), (c, d, f, e)):
        n = max(8, round((low1-low0).length/.24))
        for i in range(n+1):
            s = i/n
            foot = low0.lerp(low1, s)
            top = high0.lerp(high1, s)
            tube([foot+Y*.035, foot.lerp(top, .5)+Y*.05, top+Y*.035], .058, tile_red, 5)
    for foot, top, other in ((b, f, c), (d, e, a)):
        for i in range(1, 8):
            tube([foot.lerp(other, i/8)+Y*.035, foot.lerp(other, i/8).lerp(top, .88)+Y*.035], .058, tile_red, 5)
    for p, q in ((e, f), (a, e), (b, f), (c, f), (d, e)):
        tube([p+Y*.07, q+Y*.07], .075, tile_red, 6)
    for p, q in ((a, b), (b, c), (c, d), (d, a)):
        rod(p-Y*.02, q-Y*.02, .05, istrian_shade, 6)


def palazzo(name, width, depth, floors, plan):
    floor = 2.106
    h = floors*floor+.213
    front = depth*.5
    cuboid(v(0, h*.5, 0), width, h, depth, stucco)
    # Rusticated water storey with a voussoired boat door.
    for k in range(4):
        y = .12+k*.19
        cuboid(v(0, y, front+.03), width+.05, .15, .07, istrian_shade if k % 2 else istrian)
    for side in (-1, 1):
        for k in range(round(h/.3)):
            cuboid(v(side*(width*.5-.11+(k % 2)*.035), .93+k*.3, front+.018),
                   .2+(k % 2)*.07, .22, .045, istrian) if .93+k*.3 < h-.2 else None
    door_half = .5
    head = arch_path(door_half, 1.12, plan["door_point"], 7)
    fan([v(-door_half, 0, front+.09), v(door_half, 0, front+.09)]+[p+Z*(front+.09) for p in head], walnut)
    for i in range(-3, 4):
        cuboid(v(i*.13, .6, front+.1), .016, 1.12, .016, iron)
    path = [v(door_half+.06, 0, front+.11)]+[v(p.x*1.12, p.y+.07, front+.11) for p in head]+[v(-door_half-.06, 0, front+.11)]
    tube(path, .085, istrian, 6)
    ball(v(0, max(p.y for p in head)+.17, front+.14), .11, gold, 8)
    for side in (-1, 1):
        x = side*width*.33
        window(x, .86, front, .27, .84, plan["door_point"], side < 0)
        for k in (-.14, 0, .14):
            rod(v(x+k, .86, front+.11), v(x+k, 1.54, front+.11), .014, iron, 5)
    # Upper storeys follow each palazzo's own rhythm of bays.
    for j in range(1, floors):
        base = j*floor+.12
        cuboid(v(0, base-.09, front+.05), width+.14, .1, .13, istrian)
        cuboid(v(0, base-.17, front+.022), width, .07, .05, stucco_shade)
        style = plan["storeys"][j-1]
        xs, half, pointed = style["xs"], style["half"], style["pointed"]
        for i, x in enumerate(xs):
            window(x, base+.24, front, half, style["tall"], pointed, (i+j+floors) % 3 != 0,
                   shutters=i in style.get("shutters", ()), sill="balcony" not in style)
        if style.get("columns"):
            for x in style["columns"]:
                turn(v(x, base+.1, front+.13), Y, [(0, .085), (.08, .085), (.12, .056), (1.04, .046),
                     (1.1, .075), (1.2, .095)], istrian, 10)
        for cx, span in style.get("balcony", ()):
            balcony(cx, base+.12, front, span)
        if style.get("roundel"):
            for x in style["roundel"]:
                ring(v(x, base+1.62, front+.07), .17, .045, istrian, Z, 24)
                disk(v(x, base+1.62, front+.045), .15, .04, verdigris if j % 2 else enamel_oxide, Z, 18)
    cuboid(v(0, h-.1, front+.06), width+.14, .12, .14, istrian)
    for k in range(round(width/.3)):
        cuboid(v(-width*.5+.15+k*.3, h+.015, front+.1), .12, .12, .2, istrian)
    cuboid(v(0, h+.12, 0), width+.26, .11, depth+.3, istrian)
    tiled_roof(width, depth, h+.2)
    # A flared Venetian chimney pot.
    for x, z in plan["chimneys"]:
        cuboid(v(x, h+.85, z), .28, 1.0, .28, stucco)
        turn(v(x, h+1.34, z), Y, [(0, .17), (.34, .33), (.42, .33), (.47, .14)], brick_venice, 10)
    # Side and canal-back windows so no face is a blank card.
    for j in range(floors):
        y = j*floor+.55
        for side in (-1, 1):
            for z in (-depth*.22, depth*.22):
                cuboid(v(side*(width*.5+.015), y+.5, z), .03, 1.0, .52, pane_dim)
                cuboid(v(side*(width*.5+.04), y+1.05, z), .07, .09, .66, istrian)
                cuboid(v(side*(width*.5+.04), y-.04, z), .1, .08, .66, istrian)
    commit(name, crease=.6)


def palazzi():
    w = 5.48
    palazzo("PalazzoLoggia", w, 4.45, 3, {
        "door_point": .55, "chimneys": [(-1.8, -1.0), (1.6, .6)],
        "storeys": [
            {"xs": [-1.95, -.63, -.21, .21, .63, 1.95], "half": .19, "pointed": .75, "tall": 1.42,
             "columns": [-.84, -.42, 0, .42, .84], "balcony": [(0, 2.1)], "shutters": (0, 5),
             "roundel": [-1.22, 1.22]},
            {"xs": [-1.82, -.62, .62, 1.82], "half": .29, "pointed": .6, "tall": 1.3, "shutters": (0, 3)},
        ]})
    palazzo("PalazzoBalconies", w, 4.45, 4, {
        "door_point": 0.0, "chimneys": [(1.75, -.9), (-.9, -1.2)],
        "storeys": [
            {"xs": [-1.8, -.6, .6, 1.8], "half": .28, "pointed": .7, "tall": 1.36,
             "balcony": [(-1.2, 1.9), (1.2, 1.9)]},
            {"xs": [-1.8, -.3, .3, 1.8], "half": .26, "pointed": 0.0, "tall": 1.32,
             "shutters": (0, 3), "balcony": [(0, 1.3)]},
            {"xs": [-1.8, -.6, .6, 1.8], "half": .23, "pointed": .3, "tall": 1.04, "shutters": (1, 2)},
        ]})
    palazzo("PalazzoTerrace", w, 4.45, 2, {
        "door_point": .9, "chimneys": [(-1.9, .4)],
        "storeys": [
            {"xs": [-1.82, -.66, 0, .66, 1.82], "half": .25, "pointed": .95, "tall": 1.45,
             "columns": [-.99, -.33, .33, .99], "balcony": [(0, 2.6)], "shutters": (0, 4),
             "roundel": [-1.24, 1.24]},
        ]})
    export("foundry_palazzo_kit")


def campanile():
    """Brick belltower, 13.8 m to the top of the belfry, spire above."""
    h, half = 13.8, 1.43
    cuboid(v(0, (h-2.9)*.5, 0), half*1.86, h-2.9, half*1.86, brick_venice)
    cuboid(v(0, .3, 0), half*2.34, .6, half*2.34, istrian_shade)
    cuboid(v(0, .72, 0), half*2.16, .28, half*2.16, istrian)
    faces = ((X, Z), (-Z, X), (-X, -Z), (Z, -X))
    for u, n in faces:
        # Pilaster strips, brick courses and two recessed arched bays.
        for s in (-.82, 0, .82):
            cuboid(n*(half*.95)+u*s*half+Y*((h-2.9)*.5+.45), .34 if s else .24, h-3.8, .14, brick_venice, u)
        y = 1.1
        while y < h-3.3:
            for s in (-.41, .41):
                cuboid(n*(half*.932)+u*s*half+Y*y, half*.56, .035, .02, brick_venice_dark, u)
            y += .42
        for s in (-.41, .41):
            tube([n*(half*1.01)+u*(s*half+p.x)+Y*p.y for p in arch_path(.34, h-3.85, 0, 6)], .075, brick_venice, 6)
        for y in (4.3, 7.4):
            cuboid(n*(half*.96)+Y*y, .34, .72, .08, pane_dim, u)
            tube([n*(half*1.0)+u*p.x+Y*p.y for p in [v(.2, y-.38, 0)]+arch_path(.2, y+.34, .4, 5)+[v(-.2, y-.38, 0)]],
                 .045, istrian, 6)
    for y, s, t in ((h-2.95, 2.3, .26), (h-2.66, 2.16, .14), (h-.2, 2.34, .2), (h+.04, 2.5, .16)):
        cuboid(v(0, y, 0), half*s, t, half*s, istrian)
    # Belfry: three open arches a side on slender columns around a bronze bell.
    cuboid(v(0, h-1.45, 0), half*1.3, 2.7, half*1.3, walnut)
    for u, n in faces:
        for s in (-1, -.333, .333, 1):
            foot = n*(half*.96)+u*s*half*.9+Y*(h-2.58)
            turn(foot, Y, [(0, .14), (.12, .14), (.18, .09), (1.42, .08), (1.52, .15), (1.6, .15)], istrian, 8)
        for s in (-.667, 0, .667):
            tube([n*(half*.98)+u*(s*half*.9+p.x)+Y*p.y for p in arch_path(.3, h-.98, 0, 6)], .085, istrian, 6)
        cuboid(n*(half*.96)+Y*(h-.45), half*2, .34, .16, brick_venice, u)
        cuboid(n*(half*1.02)+Y*(h-2.2), half*1.9, .08, .1, istrian, u)
        for i in range(7):
            cuboid(n*(half*1.02)+u*(-.9+i*.3)*half*.9+Y*(h-2.4), .08, .34, .08, istrian, u)
    turn(v(0, h-1.95, 0), Y, [(0, .62), (.18, .52), (.6, .36), (.92, .29), (1.05, .1)], brass, 20)
    ring(v(0, h-1.93, 0), .6, .05, gold, Y, 32)
    # Attic block, pyramid spire with ribs, corner pinnacles and a gilt angel.
    cuboid(v(0, h+.55, 0), half*1.7, .9, half*1.7, brick_venice)
    for u, n in faces:
        ring(n*(half*.86)+Y*(h+.55), .28, .055, istrian, n, 24)
        disk(n*(half*.855)+Y*(h+.55), .25, .04, pane_warm, n, 18)
    cuboid(v(0, h+1.08, 0), half*1.92, .18, half*1.92, istrian)
    base, apex = h+1.17, h+4.0
    corners = [v(half*.86*sx, base, half*.86*sz) for sx, sz in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
    tip = v(0, apex, 0)
    for a, b in zip(corners, corners[1:]+corners[:1]):
        fan([a, b, tip], verdigris)
        tube([a, tip], .075, istrian, 6)
        for k in (.25, .5, .75):
            tube([a.lerp(b, k)+Y*.02, tip], .028, verdigris, 4)
    for c in corners:
        turn(c+v(c.x*.14, -.06, c.z*.14), Y, [(0, .16), (.3, .16), (.36, .2), (.9, .02)], istrian, 8)
    ball(v(0, apex+.12, 0), .2, gold, 12)
    rod(v(0, apex+.2, 0), v(0, apex+.95, 0), .035, gold, 8)
    turn(v(0, apex+.34, 0), Y, [(0, .17), (.34, .06), (.44, .075)], gold, 10)
    ball(v(0, apex+.86, 0), .07, edge, 8)
    for s in (-1, 1):
        fan([v(0, apex+.66, 0), v(s*.42, apex+.92, 0), v(s*.34, apex+.6, 0), v(s*.1, apex+.48, 0)], gold)
    commit("Campanile", crease=.6)
    export("foundry_campanile")


# ------------------------------------------------------- Volcano and viaduct
def volcano():
    """Fractured peak in crater-local space; the rim sits at y=0."""
    around, down = 232, 60
    fissures = [(1.01+.382*i*1.7, .0 if i % 2 == 0 else .22, .55+.38*abs(sin(i*3.23+1.7)), i) for i in range(9)]

    def wrap(a):
        return (a+pi) % tau-pi

    def fissure_at(a, t):
        best = 9.0
        width = 0.0
        for start, lo, hi, i in fissures:
            if not lo <= t <= hi:
                continue
            path = start+.085*sin(t*17+i)+.035*sin(t*51+i*2)+.26*(t-lo)*(1 if i % 3 else -1)
            radius = 2.3+9.466*t+10.72*t*t
            gap = abs(wrap(a-path))*radius
            if i % 4 == 0 and t > lo+.2:
                gap = min(gap, abs(wrap(a-path-.34*(t-lo-.2)))*radius)
            wide = .12+.34*(1-t)*(1-.6*(t-lo)/max(.1, hi-lo))
            if gap-wide < best:
                best, width = gap-wide, wide
        return best, width

    def surface(a, t):
        ray = radial(a, X, Z)
        ridge = abs(sin(a*7+1.9*sin(a*3)+t*2.4))**.6
        gully = abs(sin(a*17-t*5.0))**1.3
        broad = rough(v(cos(a)*2.2, t*3.4, sin(a)*2.2))
        fine = rough(v(cos(a)*7.5, t*11, sin(a)*7.5))
        radius = 2.30+9.466*t+10.72*t*t
        radius += (ridge-.55)*(.5+3.0*t)+(gully-.4)*(.15+.8*t)+broad*(.35+2.2*t)+fine*(.2+.75*t)
        gap, wide = fissure_at(a, t)
        if gap < 0:
            radius -= .5+wide*.5
        elif gap < .28:
            radius -= .12
        ledge = .34*sin(t*31+broad*5)*min(1, t*5)
        y = -22.1*t+ledge+.55*fine
        if t < .12:
            y += (1-t/.12)*(1.0*rough(v(cos(a)*5.1, 9, sin(a)*5.1))+.5*sin(a*11)*sin(a*5))
        return ray*max(1.6, radius)+Y*y

    angles = [tau*i/around for i in range(around)]
    ts = [(j/down)**1.18 for j in range(down+1)]
    rows = [[surface(a, t) for a in angles] for t in ts]

    def paint(j, i):
        a, t = angles[i]+tau*.5/around, (ts[j]+ts[j+1])*.5
        gap, wide = fissure_at(a, t)
        if gap < -wide*.35:
            return pour if t < .2 else molten
        if gap < 0:
            return molten
        if gap < .3:
            return crag_dark
        ridge = abs(sin(a*7+1.9*sin(a*3)+t*2.4))**.6
        if t < .09+.05*sin(a*9):
            return crag_warm
        return crag_light if ridge > .9 else (crag_dark if ridge < .36 else crag)

    grid([list(reversed(r)) for r in rows], lambda j, i: paint(j, around-2-i if i < around-1 else around-1), True)
    # The jagged lip folds inward to a molten lake.
    inner = [[p*k+Y*(drop-p.y*(1-k)) for p, k in ((q, scale) for q in rows[0])]
             for scale, drop in ((.82, -.6), (.64, -1.9), (.5, -2.6))]
    grid([rows[0], inner[0]], crag_warm, True)
    grid([inner[0], inner[1]], crag_dark, True)
    grid([inner[1], inner[2]], molten, True)
    fan(inner[2], pour)
    for i in range(around//16):
        p = rows[0][i*16+3]
        height = .3+.7*chance(i, 3)
        turn(p-Y*.7, (Y+p.normalized()*.3), [(0, 1.05), (height*.6, .72), (height+.35, .12)], crag, 5)
    # Fallen blocks broken off around the foot.
    for i in range(46):
        a = tau*chance(i, 7)
        t = .72+.27*chance(i, 11)
        p = surface(a, t)
        r = .45+1.05*chance(i, 13)**2
        turn(p*1.012-Y*r*.3, (Y+radial(a, X, Z)*.5), [(-r*.4, r*.7), (r*.25, r), (r*.85, r*.55), (r*1.15, .02)],
             crag_light if i % 3 == 0 else crag, 5)
    commit("CraggyVolcano", crease=.32)
    export("foundry_volcano")


def viaduct():
    """Stone arcade from the foot of the west pier; deck top at y=5.06."""
    span, piers, deck = 6.424, 6, 5.06
    top, base, spring = 4.3, -2.6, 1.52
    for j in range(piers):
        x = span*j
        rows = []
        for y, hx, hz in ((base, 1.22, 1.38), (-1.5, 1.14, 1.28), (-1.42, .92, 1.02), (spring-.22, .68, .84),
                          (spring-.18, .84, .98), (spring, .84, .98)):
            rows.append([v(x-hx, y, -hz), v(x-hx, y, hz), v(x, y, hz+hz*.42*(y < spring-.2)),
                         v(x+hx, y, hz), v(x+hx, y, -hz), v(x, y, -hz-hz*.42*(y < spring-.2))])
        grid(rows, lambda j, i: bridge_dark if j < 2 else bridge_stone, True)
        fan(rows[-1], bridge_pale)
        cuboid(v(x, (spring+top)*.5, 0), 1.18, top-spring, 1.66, bridge_stone)
        for side in (-1, 1):
            # Tapered buttress climbing the face to the cornice.
            prism([(0, spring), (.42, spring), (.18, top), (0, top)], .5, bridge_stone,
                  v(x, 0, side*.8), Z*side, Y)
            cuboid(v(x, top-.12, side*1.02), .66, .2, .34, bridge_pale)
            for k in range(12):
                y = -1.2+k*.23
                if y < spring-.35:
                    cuboid(v(x+(.26 if k % 2 else -.2), y, side*(1.0-.055*k*.5)), .42, .13, .1, bridge_stone)
    radius = (span-1.18)*.5
    rise = top-spring-.36
    for j in range(piers-1):
        cx = span*(j+.5)
        count = 19
        for k in range(count):
            a0, a1 = pi*k/count+.007, pi*(k+1)/count-.007
            key = k == count//2
            out = .46 if key else (.36 if k % 2 else .3)
            for side in (-1, 1):
                ring_pts = [v(cx-radius*cos(a), spring+rise*sin(a), 0) for a in (a0, a1)]
                outer_pts = [v(cx-(radius+out)*cos(a), spring+(rise+out)*sin(a), 0) for a in (a1, a0)]
                front = [p+Z*side*(.9 if key else .86) for p in ring_pts+outer_pts]
                back = [p+Z*side*.66 for p in ring_pts+outer_pts]
                sweep([back, front] if side > 0 else [front, back],
                      bridge_pale if k % 2 == 0 or key else bridge_stone)
        arc = [v(cx-radius*cos(pi*k/24), spring+rise*sin(pi*k/24), 0) for k in range(25)]
        grid([[p+Z*z for p in arc] for z in (-.72, .72)], bridge_dark)
        for side in (-1, 1):
            grid([[p+Z*side*.72 for p in arc], [v(p.x, top, side*.72) for p in arc]], bridge_stone)
            for k in (5, 19):
                ring(v(arc[k].x, (arc[k].y+top)*.5+.12, side*.75), .26, .06, bridge_pale, Z, 20)
    end = span*(piers-1)
    cuboid(v(end*.5, (top+deck)*.5-.1, 0), end+1.2, .42, 1.62, bridge_stone)
    cuboid(v(end*.5, deck-.09, 0), end+1.3, .18, 1.98, bridge_pale)
    for i in range(int(end/.55)+1):
        for side in (-1, 1):
            cuboid(v(i*.55, deck-.28, side*.9), .18, .2, .2, bridge_pale)
    for side in (-1, 1):
        for i in range(int(end/.8)+1):
            cuboid(v(i*.8, deck+.27, side*.86), .12, .5, .12, bridge_pale)
        cuboid(v(end*.5, deck+.54, side*.86), end+.62, .09, .17, bridge_pale)
        rod(v(-.3, deck+.14, side*.42), v(end+.3, deck+.14, side*.42), .045, iron, 6)
    for i in range(int(end/.42)+1):
        cuboid(v(i*.42, deck+.045, 0), .16, .08, 1.18, bridge_dark)
    for j in range(piers-1):
        for k in range(5):
            p = v(span*j+k*span/5, deck+.55, .86)
            rod(p, p+Y*.52, .035, iron, 6)
            turn(p+Y*.52, Y, [(0, .05), (.06, .12), (.22, .1), (.3, .02)], light, 8)
            disk(p+Y*.84, .1, .04, gold, Y, 8)
    # Last reach up to the eastern cliff.
    a, b = v(end, deck-.35, 0), v(40.93, 5.198, -1.03)
    strut(a, b, .78, 1.55, bridge_stone, Z)
    strut(a+Y*.46, b+Y*.46, .17, 1.9, bridge_pale, Z)
    for k, width in ((.5, 1.0), (.97, 1.2)):
        mid = a.lerp(b, k)
        rows = [[v(mid.x+sx*hx, y, mid.z+sz*hz) for sx, sz in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
                for y, hx, hz in ((base, width, width*1.2), (mid.y-.9, width*.55, width*.75))]
        grid(rows, bridge_stone, True)
        cuboid(v(mid.x, mid.y-.75, mid.z), width*1.5, .3, width*1.8, bridge_pale)
    for lo, hi in ((0.0, .5), (.5, .97)):
        p, q = a.lerp(b, lo), a.lerp(b, hi)
        arc = [p.lerp(q, .5-.43*cos(pi*i/20))+Y*(-2.9+2.35*sin(pi*i/20)) for i in range(21)]
        for side in (-.6, .6):
            tube([r+Z*side for r in arc], .2, bridge_pale, 6)
            grid([[r+Z*side for r in arc], [v(r.x, p.lerp(q, (i/20)).y-.3, r.z+side) for i, r in enumerate(arc)]], bridge_stone)
    commit("StoneViaduct", crease=.55)
    export("foundry_viaduct")


# ----------------------------------------------------- Kiln and chandelier
def kiln_radius(y):
    t = max(0.0, min(1.0, (y-2.0)/1.31))
    return 1.29*sqrt(1-t*t)


def kiln():
    """Domed glass furnace on the plinth top (y=.205), fire mouth toward +Z."""
    turn(O, Y, [(.2, 1.32), (.4, 1.32), (.46, 1.24)], kiln_mortar, 40)
    profile = [(y, max(.3, kiln_radius(y)-.045)) for y in [.44+i*.2 for i in range(15)]]
    turn(O, Y, [p for p in profile if p[0] < 3.2]+[(3.2, .38)], kiln_mortar, 40)
    rows = 17
    for row in range(rows):
        lo = .46+row*(3.2-.46)/rows
        hi = .46+(row+1)*(3.2-.46)/rows-.02
        bottom, top = kiln_radius(lo), max(.36, kiln_radius(hi))
        count = max(10, round(22*bottom))
        for i in range(count):
            a0 = tau*(i+.5*(row % 2))/count+.012/max(bottom, .5)
            a1 = tau*(i+1+.5*(row % 2))/count-.012/max(bottom, .5)
            mid = (a0+a1)*.5
            if abs((mid-pi*.5+pi) % tau-pi) < .66 and hi < 2.12:
                continue
            paint = (kiln_red, kiln_orange, kiln_deep, kiln_red)[int(chance(i, row)*4)]
            outer = [radial(a0, X, Z)*bottom+Y*lo, radial(a1, X, Z)*bottom+Y*lo,
                     radial(a1, X, Z)*top+Y*hi, radial(a0, X, Z)*top+Y*hi]
            back = [v(p.x*.95, p.y, p.z*.95) for p in outer]
            sweep([back, outer], paint)
    for y in (.5, 2.16):
        r = kiln_radius(y)
        turn(O, Y, [(y-.07, r+.015), (y-.06, r+.055), (y+.06, r+.055), (y+.07, r+.015)], iron, 48)
        for i in range(24):
            ray = radial(tau*(i+.5)/24, X, Z)
            if ray.z > .8 and y < 2:
                continue
            ball(ray*(r+.062)+Y*y, .03, gold, 6)
        for a in (.3, pi-.3, pi*1.5):
            ray = radial(a, X, Z)
            for s in (-.07, .07):
                cuboid(ray*(r+.08)+ray.cross(Y)*s+Y*y, .045, .19, .09, iron, ray.cross(Y))
            rod(ray*(r+.1)+ray.cross(Y)*(-.13)+Y*y, ray*(r+.1)+ray.cross(Y)*.13+Y*y, .026, steel, 6)
    for i in range(8):
        a = tau*(i+.5)/8
        ray = radial(a, X, Z)
        if ray.z > .74:
            continue
        tube([ray*(kiln_radius(y)+.035)+Y*y for y in (.5, 1.1, 1.7, 2.16)], .032, iron, 6)
    # A deep arched porch: three stepped voussoir rings around the fire.
    spring = 1.25
    for depth, radius, width, paint in ((1.50, .66, .17, kiln_orange), (1.40, .56, .11, kiln_deep),
                                        (1.32, .47, .1, kiln_mortar)):
        for k in range(11):
            a0, a1 = pi*k/11+.012, pi*(k+1)/11-.012
            pts = [v(cos(a)*radius, spring+sin(a)*radius, 0) for a in (a0, a1)]
            pts += [v(cos(a)*(radius+width), spring+sin(a)*(radius+width), 0) for a in (a1, a0)]
            sweep([[p+Z*(depth-.34) for p in pts], [p+Z*depth for p in pts]], paint)
        for side in (-1, 1):
            for k in range(4):
                y = .5+k*(spring-.5)/4
                cuboid(v(side*(radius+width*.5), y+(spring-.5)/8, depth-.17), width, (spring-.5)/4-.018, .34, paint)
    opening = [v(-.47, .52, 1.23), v(.47, .52, 1.23)]+[v(cos(pi*i/14)*.47, spring+sin(pi*i/14)*.47, 1.23) for i in range(15)]
    fan(opening, fire)
    fan([v(p.x*.7, .52+(p.y-.52)*.66, 1.245) for p in opening], molten)
    for i in range(7):
        x = (i-3)*.118
        height = .3+.5*(1-abs(x)*1.8)*(.7+.3*cos(i*4.22))
        flame = curve(v(x, .58, 1.28), v(x+.14*sin(i), .58+height*.4, 1.3), v(x-.12*sin(i), .58+height*.7, 1.3),
                      v(x+.04, .58+height, 1.29), 9)
        tube(flame, lambda f: .065*(1-f)**.8+.004, pour if i % 2 else molten, 5)
    cuboid(v(0, .47, 1.42), 1.5, .13, .34, iron)
    cuboid(v(0, .55, 1.44), 1.3, .045, .32, brass)
    tube([v(cos(pi*i/20)*.85, spring+sin(pi*i/20)*.85, 1.47) for i in range(21)], .05, copper, 8)
    for i in range(9):
        a = pi*i/8
        ball(v(cos(a)*.85, spring+sin(a)*.85, 1.52), .045, edge, 8)
    # Crown collar and a flanged copper exhaust elbow back to the manifold.
    turn(v(0, 3.14, 0), Y, [(0, .56), (.12, .55), (.19, .39), (.34, .36), (.39, .25), (.48, .25)], brass, 24)
    path = [v(0, 3.55, 0), v(0, 4.0, 0), v(0, 4.36, 0)]
    path += [v(0, 4.36+.64*sin(pi*.5*i/10), -.64+.64*cos(pi*.5*i/10)) for i in range(1, 11)]
    tube(path, .19, copper, 16)
    rod(v(0, 5.0, -.64), v(0, 4.739, -.64), .19, copper, 16)
    for c, axis in ((v(0, 3.74, 0), Y), (v(0, 4.34, 0), Y), (v(0, 5.0, -.66), Z)):
        disk(c, .265, .075, brass, axis, 24)
        for i in range(8):
            u = axis.orthogonal().normalized()
            ray = radial(tau*i/8, u, axis.cross(u))
            disk(c+ray*.232, .024, .11, edge, axis, 6)
    for side in (-1, 1):
        for y in (.72, 1.36):
            strut(v(side*.86, y, 1.2), v(side*1.04, y, .9), .07, .05, iron, Y)
            ball(v(side*1.03, y, .95), .038, gold, 6)
    commit("GlassKiln", crease=.55)
    export("foundry_kiln")


def chandelier():
    """Five blown-glass spirals hung from a gilt crown at the origin."""
    glass = [g_honey, g_aqua, g_indigo, g_rose, g_honey]
    rod(v(0, -.78, 0), v(0, .12, 0), .06, gold, 12)
    for y, r in ((-.16, .11), (-.42, .15), (-.66, .11)):
        sphere(v(0, y, 0), r, g_honey if y == -.42 else gold)
    turn(O, Y, [(-.94, .02), (-.86, .36), (-.74, .43), (-.68, .34), (-.6, .17), (-.55, .02)], gold, 32)
    ring(v(0, -.74, 0), .43, .028, edge, Y, 48)
    count = 96
    for i in range(5):
        angle = tau*i/5

        def helix(f, extra=0.0, lift=0.0):
            radius = .11+(1.02+.15*cos(9*f+i))*sin(pi*f**.718)+extra
            return v(0, -.86-3.79*f+lift, 0)+radial(angle+f*tau*1.648, X, Z)*radius

        path = [helix(k/count) for k in range(count+1)]
        tube(path, lambda f: (.032+.105*sin(pi*f))*(1+.13*sin(f*pi*17)), glass[i], 12)
        tube([helix(k/count, .03+.11*sin(pi*k/count), .045) for k in range(3, count-2)],
             lambda f: .006+.014*sin(pi*f), marble, 5)
        for f in (.18, .4, .62, .82):
            p = helix(f, .02)
            thick = .032+.105*sin(pi*f)
            ball(p, thick*1.28, glass[i], 10)
            if f in (.4, .82):
                drop = .34+.14*(i % 2)
                rod(p, p-Y*drop, .006, gold, 5)
                turn(p-Y*(drop+.14), Y, [(-.13, .006), (-.07, .07), (.02, .065), (.1, .022), (.15, .012)],
                     glass[(i+2) % 5], 10)
        ball(path[-1], .062, edge, 10, 1.7)
        arm = curve(v(0, -.72, 0), radial(angle, X, Z)*.55+v(0, -.48, 0), radial(angle, X, Z)*.85+v(0, -.72, 0),
                    radial(angle, X, Z)*.74+v(0, -.99, 0), 16)
        tube(arm, .018, gold, 6)
        turn(arm[-1], Y, [(-.13, .012), (-.06, .08), (.02, .055), (.06, .015)], glass[(i+1) % 5], 10)
    turn(v(0, -4.82, 0), Y, [(-.28, .004), (-.18, .075), (-.02, .11), (.12, .065), (.22, .02)], g_honey, 20)
    ball(v(0, -5.14, 0), .045, gold, 10)
    commit("MuranoSpiral", crease=1.2)
    export("foundry_chandelier")


# ----------------------------------------------------------- Console shells
def rivets(points, axis, r=.035, paint=edge):
    for p in points:
        turn(p, axis, [(0, r), (r*.55, r*.75), (r*.85, .004)], paint, 8)


def rail(a, b, count, axis, r=.035, paint=edge):
    rivets([a.lerp(b, (i+.5)/count) for i in range(count)], axis, r, paint)


def foundry_shells():
    # Glass table: authored around the slab centre, face toward +Z.
    for side in (-1, 1):
        x = side*3.42
        cuboid(v(x, -.08, -.08), .44, 4.46, .42, enamel_teal)
        for dx in (-.245, .245):
            tube([v(x+dx, -2.2, .14), v(x+dx, 2.1, .14)], .05, brass, 8)
        for y in (-1.45, -.05, 1.35):
            cuboid(v(x, y, .15), .34, 1.08, .05, enamel_oxide if y == -.05 else enamel_teal)
            for sx in (-.13, .13):
                rail(v(x+sx, y-.5, .175), v(x+sx, y+.5, .175), 5, Z, .026)
        for y in (-2.22, -.75, .65, 2.12):
            cuboid(v(x, y, .12), .6, .13, .16, brass)
        turn(v(x, 2.2, -.06), Y, [(0, .34), (.14, .34), (.2, .22), (.46, .17), (.52, .24)], brass, 20)
        turn(v(x, 2.72, -.06), Y, [(0, .12), (.1, .21), (.28, .18), (.4, .02)], light, 14)
        disk(v(x, 3.14, -.06), .09, .06, gold)
    cuboid(v(0, 2.34, -.22), 6.5, .34, .18, enamel_teal)
    for y in (2.19, 2.52):
        tube([v(-3.2, y, -.12), v(3.2, y, -.12)], .045, brass, 8)
    rail(v(-3.1, 2.34, -.125), v(3.1, 2.34, -.125), 26, Z, .032)
    crest = v(.75, 2.52, -.16)
    for i in range(13):
        a = pi*i/12
        strut(crest+radial(a)*.3, crest+radial(a)*(.82 if i % 2 == 0 else .62), .075, .07, brass, Z)
    tube([crest+radial(pi*i/24)*.3 for i in range(25)], .06, gold, 8)
    disk(crest+Z*.02, .2, .12, gold, Z, 32)
    ring(crest+Z*.09, .14, .022, edge, Z, 32)
    # Sloped desk lip below the board, with a pair of pressure dials.
    prism([(-.14, -2.36), (.42, -2.36), (.46, -2.27), (.3, -2.12), (-.14, -2.08)],
          7.3, enamel_oxide, O, Z, Y)
    tube([v(-3.65, -2.27, .46), v(3.65, -2.27, .46)], .05, brass, 8)
    rail(v(-3.5, -2.19, .39), v(3.5, -2.19, .39), 30, v(0, .66, .75), .028)
    # Gauges ride the side pilasters, clear of the tiles and the mould.
    for x, y in ((-3.42, -1.45), (3.42, .9)):
        c = v(x, y, .24)
        disk(c, .23, .12, brass, Z, 28)
        disk(c+Z*.065, .18, .02, cream, Z, 28)
        for i in range(9):
            ray = radial(-.5+i*.52)
            strut(c+Z*.08+ray*.12, c+Z*.08+ray*.165, .014, .008, ink, Z)
        strut(c+Z*.09, c+Z*.09+radial(2.1+x)*.14, .018, .01, ruby, Z)
    commit("GlassworksShell", crease=.6)

    # Sun press: authored around the bed centre, the visitor at +Z.
    profile = [(0, -.62), (.66, -.62), (.7, -.52), (.62, -.44), (.56, -.2), (.34, -.02), (.3, .06), (0, .06)]
    prism([(a, b) for a, b in profile], 6.5, enamel_oxide, v(0, 0, 2.34), Z, Y)
    tube([v(-3.3, -.53, 3.04), v(3.3, -.53, 3.04)], .055, brass, 10)
    tube([v(-3.3, .05, 2.66), v(3.3, .05, 2.66)], .05, brass, 10)
    slope = v(0, .52, .85).normalized()
    for x in (-2.25, -.78, .78, 2.25):
        cuboid(v(x, -.21, 2.88), 1.22, .34, .04, enamel_teal, X, v(0, .85, -.52).normalized())
        for dx in (-.52, .52):
            for k in (-.13, .13):
                rivets([v(x+dx, -.21+k*.85, 2.905-k*.52)], slope, .03)
    hub = v(0, -.2, 2.9)
    for i in range(16):
        ray = X*cos(tau*i/16)+v(0, .85, -.52).normalized()*sin(tau*i/16)
        strut(hub+ray*.09+slope*.04, hub+ray*(.24 if i % 2 == 0 else .18)+slope*.04, .035, .025, gold, slope)
    disk(hub+slope*.04, .1, .06, gold, slope, 24)
    for side in (-1, 1):
        x = side*3.44
        cuboid(v(x, -.3, .0), .34, .56, 4.66, enamel_teal)
        for y in (-.53, -.02):
            tube([v(x+side*.17, y, -2.35), v(x+side*.17, y, 2.35)], .045, brass, 8)
        rail(v(x, .0, -2.2), v(x, .0, 2.2), 18, Y, .032)
        for z in (-2.42, 2.5):
            turn(v(x, -.62, z), Y, [(0, .34), (.12, .34), (.18, .26), (.56, .24), (.62, .31), (.72, .31), (.8, .17),
                                    (.92, .2), (1.04, .14), (1.12, .02)], brass, 24)
            ring(v(x, -.3, z), .255, .025, edge, Y, 32)
    cuboid(v(0, -.3, -2.4), 6.6, .56, .2, enamel_teal)
    commit("ForgeShell", crease=.6)
    export("foundry_console_shell")


def express_shells():
    # Junction: the lever desk, authored in the desk's own tilted frame.
    for side in (-1, 1):
        x = side*2.86
        prism([(-.88, -.34), (.88, -.34), (.9, -.02), (.72, .34), (-.6, .44), (-.88, .28)],
              .24, mahogany, v(x, 0, 0), -Z*-1, Y)
        tube([v(x, .3, -.86), v(x, .46, -.6), v(x, .36, .72), v(x, .02, .91)], .05, brass, 8)
        for z in (-.6, 0, .6):
            rivets([v(x+side*.12, .02, z)], X*side, .05)
        ball(v(x, .52, -.6), .09, gold, 12)
    cuboid(v(0, -.02, .9), 5.72, .42, .16, mahogany)
    for x in (-1.9, 0, 1.9):
        cuboid(v(x, -.03, .99), 1.62, .26, .035, mahogany_dark)
        for y in (-.17, .11):
            tube([v(x-.84, y, 1.0), v(x+.84, y, 1.0)], .018, brass, 6)
        for dx in (-.84, .84):
            tube([v(x+dx, -.17, 1.0), v(x+dx, .11, 1.0)], .018, brass, 6)
        ring(v(x, -.03, 1.02), .085, .018, gold, Z, 24)
        disk(v(x, -.03, 1.01), .07, .025, enamel_teal, Z, 18)
    for y in (-.25, .21):
        tube([v(-2.95, y, .98), v(2.95, y, .98)], .035, brass, 8)
    rail(v(-2.8, -.2, .985), v(2.8, -.2, .985), 24, Z, .025)
    for x in (-2.35, -.83, .83, 2.35):
        c = v(x, .33, -.5)
        disk(c, .13, .07, brass, Y, 24)
        disk(c+Y*.04, .1, .012, cream, Y, 24)
        strut(c+Y*.052, c+Y*.052+radial(.7+x, X, Z)*.08, .012, .006, ink, Y)
        ring(c+Y*.045, .118, .016, gold, Y, 28)
    commit("JunctionDesk", crease=.6)
    # Table surround for the diorama, authored around (0, .82, -.6).
    for side in (-1, 1):
        z = side*3.98
        cuboid(v(0, -.14, z), 10.9, .3, .14, mahogany)
        tube([v(-5.5, .02, z+side*.05), v(5.5, .02, z+side*.05)], .045, brass, 8)
        tube([v(-5.5, -.3, z+side*.05), v(5.5, -.3, z+side*.05)], .035, brass, 8)
        rail(v(-5.3, -.14, z+side*.075), v(5.3, -.14, z+side*.075), 36, Z*side, .03)
    for side in (-1, 1):
        x = side*5.48
        cuboid(v(x, -.14, 0), .14, .3, 7.95, mahogany)
        tube([v(x+side*.05, .02, -4.0), v(x+side*.05, .02, 4.0)], .045, brass, 8)
        rail(v(x+side*.075, -.14, -3.8), v(x+side*.075, -.14, 3.8), 26, X*side, .03)
        for z in (-3.98, 3.98):
            turn(v(x, -.86, z), Y, [(0, .1), (.08, .17), (.2, .11), (.7, .14), (.76, .2), (.92, .2),
                                    (.98, .12), (1.08, .15), (1.18, .02)], brass, 20)
    commit("JunctionTable", crease=.6)
    # Velvet: a rail around three sides of the 6.3 m luggage bay. The carriage
    # wall and its sliding doors already dress the side where the case leaves.
    half = 3.0*1.05

    def segment(a, b, outward):
        mid = (a+b)*.5
        u = (b-a).normalized()
        length = (b-a).length
        cuboid(mid+outward*.14+Y*.17, length, .34, .2, mahogany, u)
        cuboid(mid+outward*.14+Y*.37, length, .07, .26, mahogany_dark, u)
        tube([a+outward*.14+Y*.44, b+outward*.14+Y*.44], .035, brass, 8)
        tube([a+outward*.25+Y*.05, b+outward*.25+Y*.05], .03, brass, 8)
        for i in range(max(1, int(length/.7))):
            p = a.lerp(b, (i+.5)/max(1, int(length/.7)))
            cuboid(p+outward*.245+Y*.21, .42, .17, .02, mahogany_dark, u)
            rivets([p+outward*.255+Y*.21], outward, .032)
        rail(a+outward*.14+Y*.405, b+outward*.14+Y*.405, int(length/.3), Y, .022)

    out = half+.22
    segment(v(-out, 0, -out), v(out-.1, 0, -out), -Z)
    segment(v(-out, 0, out), v(out-.1, 0, out), Z)
    segment(v(-out, 0, -out), v(-out, 0, out), -X)
    for p in [v(-out-.15, 0, sz*(out+.15)) for sz in (-1, 1)]+[v(out-.1, 0, sz*(out+.15)) for sz in (-1, 1)]:
        turn(p, Y, [(0, .2), (.1, .2), (.16, .13), (.46, .12), (.52, .18), (.6, .18), (.65, .09),
                    (.74, .12), (.83, .02)], brass, 20)
    commit("VelvetBay", crease=.6)
    # Summit: cab coaming and instrument binnacle, authored in cab space.
    for side in (-1, 1):
        x = side*.93
        rows = []
        # The right rail stops short of the luggage rack and its suitcase.
        reach = 1.05 if side < 0 else .36
        for i in range(15):
            t = i/14
            p = v(x-side*.06*t*t, 1.06+.12*sin(pi*t*.9), -.16-reach*t)
            rows.append([p+v(-.055, -.06, 0), p+v(.055, -.06, 0), p+v(.055, .035, 0),
                         p+v(0, .075, 0), p+v(-.055, .035, 0)])
        sweep(rows, mahogany)
        tube([r[3]+Y*.012 for r in rows], .024, brass, 8)
        for i in range(1, 14, 2):
            rivets([rows[i][1 if side > 0 else 0]+Y*.045+X*side*.004], X*side, .022)
        turn(rows[0][3]-Y*.03, Y, [(0, .06), (.05, .075), (.1, .04), (.14, .055), (.19, .01)], brass, 14)
    brow = [v(.92*cos(a), 1.3+.075*sin(a), -.56) for a in [pi*i/24 for i in range(25)]]
    tube(brow, .045, mahogany, 10)
    tube([p+v(0, -.005, .045) for p in brow], .016, brass, 8)
    for x, z in ((-.56, -.33), (-.24, -.33)):
        c = v(x, 1.155, z)
        disk(c, .092, .05, brass, Z, 28)
        disk(c+Z*.028, .072, .012, cream, Z, 28)
        for i in range(8):
            ray = radial(-.6+i*.6)
            strut(c+Z*.038+ray*.046, c+Z*.038+ray*.064, .007, .004, ink, Z)
        strut(c+Z*.042, c+Z*.042+radial(2.2 if x < -.4 else .9)*.056, .008, .005, ruby, Z)
        ring(c+Z*.038, .083, .01, gold, Z, 32)
    rail(v(-.86, 1.245, -.335), v(.86, 1.245, -.335), 22, Z, .016)
    commit("SummitCowl", crease=.6)
    export("express_console_shell")


# ----------------------------------------------------- Orbital lotus, shuttle
def petal(root, out, size, lift, cup, width, paint, tip_paint):
    """A cupped, pointed lotus petal rising from root along a horizontal ray."""
    side = out.cross(Y).normalized()
    a = root
    b = root+out*size*.55*cos(lift*.55)+Y*size*.3*sin(lift*.55)
    c = root+out*size*.93*cos(lift*.8)+Y*size*.68*sin(lift)
    d = root+out*size*cos(lift)+Y*size*(sin(lift)+.09)
    spine = curve(a, b, c, d, 6)
    rows = []
    for i, p in enumerate(spine):
        t = i/6
        w = width*size*(sin(pi*min(.985, t*.86+.07))**.8)*(1-t**5*.86)
        rows.append([p+side*w*s+Y*cup*size*(s*s)*sin(pi*(.15+.75*t)) for s in (-1, -.55, 0, .55, 1)])
    grid(rows, lambda j, i: tip_paint if j >= 4 else paint)
    under = [[q-Y*size*.022*(1 if 0 < k < 4 else .2) for k, q in enumerate(r)] for r in rows]
    grid([list(reversed(r)) for r in under], tip_paint if paint == bloom_pale else paint)


def lotus_bloom(name, heart, mid, tips):
    for count, size, lift, cup, width, offset, paint, tip in (
            (9, .50, .34, .10, .30, 0, mid, heart), (8, .42, .78, .15, .33, .5, mid, tips),
            (6, .31, 1.12, .18, .36, .25, heart, tips), (5, .2, 1.36, .2, .36, .75, tips, tips)):
        for i in range(count):
            out = radial(tau*(i+offset)/count, X, Z)
            petal(out*.045+Y*(.05+.05*(count < 8)), out, size, lift, cup, width, paint, tip)
    turn(O, Y, [(.0, .09), (.09, .12), (.17, .095), (.19, .02)], gold, 16)
    for i in range(9):
        ray = radial(tau*i/9, X, Z)
        tube([ray*.07+Y*.16, ray*.13+Y*.27, ray*.15+Y*.34], .006, gold, 4)
        ball(ray*.15+Y*.35, .02, light, 6)
    ball(Y*.21, .045, pour, 8)
    # Lily pads under the blossom.
    for i in range(3):
        a = tau*i/3+.5
        c = radial(a, X, Z)*.27+Y*(.012+.008*i)
        rim = [c+radial(a+.4+(tau-.8)*k/14, X, Z)*(.25+.02*sin(k*2.1))+Y*.02 for k in range(15)]
        fan([c]+list(reversed(rim)), lotus_leaf)
        tube(rim, .012, lotus_leaf, 4)
    commit(name, crease=1.2)


def lotus():
    lotus_bloom("LotusRose", bloom_pale, bloom, bloom_pale)
    lotus_bloom("LotusViolet", bloom_pale, bloom_deep, bloom)
    # Molded basin: slate body, brass ogee mouldings and sunk water.
    turn(O, Y, [(-.82, 1.5), (-.7, 1.66), (-.6, 1.66), (-.52, 1.5), (.02, 1.46), (.1, 1.58),
                (.2, 1.7), (.3, 1.71), (.34, 1.6), (.5, 1.52), (.58, 1.62), (.68, 1.64),
                (.7, 1.52), (.55, 1.46), (.55, .02)], slate, 64)
    for y, r, wire in ((-.65, 1.66, .045), (.25, 1.71, .055), (.66, 1.62, .05), (.0, 1.47, .025)):
        ring(v(0, y, 0), r, wire, gold, Y, 96)
    turn(O, Y, [(.556, 1.45), (.562, .24)], ink, 64)
    for y, r in ((.566, 1.02), (.566, .6)):
        ring(v(0, y, 0), r, .008, aqua, Y, 72)
    for i in range(24):
        a = tau*i/24
        ray = radial(a, X, Z)
        tang = Y.cross(ray)
        cuboid(ray*1.475+Y*-.24, .2, .42, .045, jade, tang)
        tube([ray*1.5+tang*.12*cos(t)+Y*(-.05+.12*sin(t)) for t in [pi*k/8 for k in range(9)]], .022, gold, 5)
        for s in (-1, 1):
            rod(ray*1.5+tang*s*.12+Y*-.46, ray*1.5+tang*s*.12+Y*-.05, .022, gold, 5)
        ball(ray*1.52+Y*.43, .045, edge, 8)
    turn(O, Y, [(.55, .3), (.66, .34), (.74, .24), (.8, .2)], gold, 24)
    commit("LotusBasin", crease=.7)
    export("orbital_lotus_planter")


def shuttle():
    """The Meridian racer with an open cockpit, bubble glazing and nose intake."""
    spine = .74
    stations = [(-2.02, .15, .13, -.035), (-1.86, .23, .19, -.025), (-1.6, .28, .23, -.02),
                (-1.25, .34, .27, -.01), (-.98, .385, .31, 0), (-.72, .42, .33, 0), (-.42, .445, .35, 0),
                (-.12, .46, .37, 0), (.16, .455, .36, 0), (.42, .44, .35, 0), (.84, .38, .30, .01),
                (1.14, .29, .23, .02), (1.30, .19, .15, .02)]
    sides = 40

    def hull(z, a, grow=0.0):
        for (z0, rx0, ry0, l0), (z1, rx1, ry1, l1) in zip(stations, stations[1:]):
            if z <= z1:
                t = max(0.0, min(1.0, (z-z0)/(z1-z0)))
                rx, ry, lift = rx0+(rx1-rx0)*t, ry0+(ry1-ry0)*t, l0+(l1-l0)*t
                break
        else:
            rx, ry, lift = stations[-1][1:]
        return v((rx+grow)*cos(a), spine+lift+(ry+grow)*sin(a), z)

    rows = [[hull(s[0], tau*i/sides) for i in range(sides)] for s in stations]
    for j in range(len(rows)-1):
        z = (stations[j][0]+stations[j+1][0])*.5
        for i in range(sides):
            h = (i+1) % sides
            mid = tau*(i+.5)/sides
            if -.98 < z < .42 and sin(mid) > .6:
                continue
            paint = cream if sin(mid) > -.08 else coral
            add([rows[j][i], rows[j][h], rows[j+1][h], rows[j+1][i]], [(0, 1, 2, 3)], paint)
    add(rows[-1], [tuple(range(sides))], ink)
    for a in (-.08, pi+.08):
        tube([hull(s[0], a, .004) for s in stations], .02, coral, 6)
    # Panel seams: hoop joints and two long belly lines.
    for z in (-1.42, -1.02, .5, .9):
        tube([hull(z, tau*i/sides, .003) for i in range(sides+1)], .008, ink, 4)
    for a in (-.62, pi+.62):
        tube([hull(z, a, .003) for z in (-1.8, -1.25, -.72, -.12, .42, .84, 1.14)], .008, ink, 4)
    for z in (-1.3, -.6, .65):
        for a in (.3, pi-.3):
            ball(hull(z, a, .006), .016, steel, 6)
    # Ringed retro intake: lip, three cowl hoops, dark throat and spinner.
    nose = v(0, spine-.035, -2.02)
    turn(nozzle_axis := nose, Z, [(.02, .15), (-.1, .19), (-.16, .175), (-.17, .14), (-.13, .12), (.02, .11)],
         gold, 36)
    for z, r in ((.06, .185), (.2, .235), (.36, .28)):
        turn(nose+Z*z, Z, [(-.035, r-.02), (-.02, r+.026), (.02, r+.026), (.035, r-.02)], gold if z > .1 else coral, 36)
    disk(nose+Z*.0, .125, .03, ink, Z, 32)
    turn(nose+Z*-.02, -Z, [(0, .07), (.09, .052), (.18, .004)], steel, 20)
    for i in range(10):
        ray = radial(tau*i/10)
        strut(nose+ray*.05-Z*.035, nose+ray.cross(Z)*.035+ray*.118-Z*.035, .03, .008, steel, Z)
    ring(nose-Z*.1, .155, .012, aqua, Z, 36)
    # Cockpit tub, seat, dashboard and yoke under the glazing.
    floor = spine+.08
    opening = []
    for z in (-.98, -.72, -.42, -.12, .16, .42):
        opening.append([hull(z, a) for a in [.643+(pi-1.286)*k/8 for k in range(9)]])
    for side_index, direction in ((0, 1), (8, -1)):
        lip = [r[side_index] for r in opening]
        low = [v(p.x*.82, floor, p.z) for p in lip]
        grid([lip, low] if direction > 0 else [low, lip], walnut)
    for r in (opening[0], opening[-1]):
        fan([v(r[0].x*.82, floor, r[0].z), v(r[-1].x*.82, floor, r[-1].z)]+list(reversed(r)), walnut)
    grid([[v(r[0].x*.82, floor, r[0].z), v(r[-1].x*.82, floor, r[-1].z)] for r in opening], ink)
    box(v(0, floor+.07, .12), .34, .11, .3, velvet)
    box(v(0, floor+.25, .31), .32, .36, .09, velvet, X, v(0, .94, .34).normalized())
    box(v(0, floor+.47, .39), .18, .12, .08, velvet)
    box(v(0, floor+.2, -.66), .5, .11, .16, leather, X, v(0, .8, .6).normalized())
    for x, paint in ((-.15, aqua), (0, light), (.15, coral)):
        disk(v(x, floor+.25, -.575), .048, .02, gold, Z, 16)
        disk(v(x, floor+.25, -.562), .033, .012, paint, Z, 14)
    rod(v(0, floor+.1, -.52), v(0, floor+.21, -.32), .022, steel, 8)
    tube([v(.13*cos(a), floor+.22+.085*sin(a), -.3) for a in [pi*(-.15+1.3*i/14) for i in range(15)]], .018, gold, 8)
    # Bubble canopy: translucent, with a brass sill, spine bow and rear hoop.
    glazing = clear_glass("Canopy bubble", "7fd8ff", .3, .3)
    heights = [(-.98, .0), (-.85, .2), (-.66, .34), (-.42, .43), (-.12, .45), (.16, .36), (.32, .22), (.42, .0)]
    bubble = []
    for z, rise in heights:
        left, right = hull(z, pi-.643), hull(z, .643)
        base = (left.y+right.y)*.5
        half = right.x
        bubble.append([v(half*cos(a), base+(hull(z, pi*.5).y-base+rise)*sin(a)**.85, z)
                       for a in [pi*k/20 for k in range(21)]])
    grid(bubble, glazing)
    for k in (0, 20):
        tube([r[k]+Y*.008 for r in bubble], .032, gold, 8)
    for j in (0, 5, 7):
        tube(bubble[j], .024 if j != 5 else .018, gold, 8)
    tube([r[10]+Y*.008 for r in bubble[5:]], .016, edge, 6)
    tube([r[6]+Y*.006 for r in bubble[1:5]], .006, marble, 4)
    for s in (-1, 1):
        front = curve(v(.34*s, .70, -.62), v(.80*s, .70, -.14), v(1.30*s, .68, .34), v(1.74*s, .72, .70), 10)
        back = curve(v(.34*s, .70, .98), v(.82*s, .70, .82), v(1.28*s, .68, .86), v(1.72*s, .72, 1.10), 10)
        for lift, paint in ((.045, cream), (-.035, coral)):
            sheet = [[a.lerp(b, k/6)+Y*lift*sin(pi*(.12+.76*k/6)) for k in range(7)] for a, b in zip(front, back)]
            grid(sheet, paint)
        band = [[a.lerp(b, f)+Y*.052 for f in (.56, .76)] for a, b in zip(front, back)]
        grid(band[1:-1], coral)
        for f in (.3, .84):
            tube([a.lerp(b, f)+Y*(.047 if f < .5 else .034) for a, b in zip(front, back)][1:-1], .006, ink, 4)
        tube(front, .034, gold, 8)
        tube(back, .024, ink, 6)
        tip = [v(1.73*s, .72, .70), v(1.79*s, 1.12, 1.02), v(1.80*s, 1.13, 1.20), v(1.72*s, .72, 1.10)]
        add(tip, [(0, 1, 2, 3)], coral)
        for a, b in zip(tip, tip[1:]+tip[:1]):
            rod(a, b, .022, gold, 6)
        ball((tip[1]+tip[2])*.5, .055, aqua, 10)
        engine = v(.60*s, .60, 0)
        turn(engine, Z, [(-.50, .10), (-.46, .19), (-.30, .235), (.45, .275), (.86, .255), (1.08, .215)], cream, 32)
        for z, r, h, m in [(.20, .282, .20, coral), (.66, .286, .08, gold), (.96, .252, .10, ink),
                           (1.12, .262, .09, gold)]:
            disk(engine+Z*z, r, h, m, Z, 32)
        turn(engine, Z, [(-.44, .15), (-.55, .2), (-.59, .185), (-.58, .14), (-.47, .11)], gold, 32)
        for z, r in ((-.34, .246), (-.22, .262)):
            ring(engine+Z*z, r, .02, gold, Z, 36)
        disk(engine+Z*-.47, .13, .02, ink, Z, 24)
        ball(engine+Z*-.49, .07, aqua, 12)
        ring(engine+Z*1.175, .205, .036, aqua, Z, 36)
        disk(engine+Z*1.17, .175, .03, thruster, Z, 24)
        turn(engine, Z, [(1.18, .13), (1.34, .085), (1.52, .008)], thruster, 16)
        strut(v(.34*s, .66, .30), v(.52*s, .62, .30), .20, .34, gold)
        foot = v(.55*s, .045, .10)
        tube([foot+v(0, .09, -.82), foot+v(0, 0, -.66), foot+v(0, 0, .62), foot+v(0, .05, .76)], .045, steel, 8)
        for z in (-.40, .42):
            rod(foot+Z*z, v(.36*s, .55, z*.8), .034, gold, 8)
    fin = [v(0, 1.02, .5), v(0, 1.82, 1.20), v(0, 1.82, 1.44), v(0, .96, 1.20)]
    heart = sum(fin, O.copy())*.25
    sweep([[p+X*d for p in fin] for d in (-.038, .038)], coral)
    for side in (-1, 1):
        add([heart+(p-heart)*.58+X*side*.043 for p in fin], [(0, 1, 2, 3)], cream)
    tube([fin[0], fin[1], fin[2], fin[3]], .026, gold, 8)
    ball(fin[2], .05, aqua, 10)
    commit("MeridianShuttle")
    export("orbital_shuttle")


# ------------------------------------------------------------ Express platform
def concourse_bench():
    """Art-Deco cast-iron bench, 1.9 m wide, facing +Z."""
    for side in (-1, 1):
        x = side*.93
        tube([v(x, 0, .3), v(x, .18, .25), v(x, .42, .27), v(x, .48, .3)], .032, iron_green, 8)
        tube(curve(v(x, 0, -.36), v(x, .3, -.14), v(x, .5, -.2), v(x, 1.08, -.34), 12), .034, iron_green, 8)
        tube(curve(v(x, .44, .3), v(x, .74, .4), v(x, .72, .02), v(x, .66, -.25), 12), .034, iron_green, 8)
        ball(v(x, .68, .33), .05, brass, 10)
        cuboid(v(x, .43, 0), .06, .07, .62, iron_green)
        for k in range(5):
            a = pi*.5*k/4
            tube([v(x, .12, -.12), v(x, .12+.27*sin(a), -.12+.27*cos(a))], .013, brass, 5)
        for z in (.3, -.36):
            disk(v(x, .02, z), .065, .04, brass, Y, 12)
    for k in range(5):
        cuboid(v(0, .47, -.19+k*.12), 1.92, .045, .095, mahogany)
    for k, y in enumerate((.64, .76, .88)):
        cuboid(v(0, y, -.235-k*.035), 1.86, .085, .04, mahogany, X, v(0, .95, -.29).normalized())
    crest = v(0, .94, -.335)
    for i in range(11):
        a = pi*i/10
        strut(crest+radial(a)*.07, crest+radial(a)*(.3 if i % 2 == 0 else .23), .032, .025, brass, Z)
    disk(crest+Z*.01, .085, .05, gold, Z, 20)
    tube([v(-.93, 1.04, -.33), v(-.4, .97, -.33), v(0, .94, -.33), v(.4, .97, -.33), v(.93, 1.04, -.33)],
         .026, brass, 8)
    tube([v(-.93, .2, .24), v(.93, .2, .24)], .016, brass, 6)
    commit("DecoBench", crease=.7)


def balustrade():
    """A 1 m bay of brass-and-emerald panel between the posts, centred."""
    for y, h, d, paint in ((.155, .075, .11, iron_green), (.86, .045, .075, brass), (.93, .085, .13, enamel_teal),
                           (.99, .035, .16, brass)):
        cuboid(v(0, y, 0), 1.0, h, d, paint)
    for x in (-.34, .34):
        cuboid(v(x, .5, 0), .034, .66, .05, brass)
    cuboid(v(0, .5, 0), .028, .66, .042, brass)
    centre = v(0, .5, 0)
    ring(centre, .2, .019, brass, Z, 24)
    disk(centre, .115, .046, enamel_teal, Z, 16)
    for side in (-1, 1):
        ring(centre+Z*side*.026, .06, .012, gold, Z, 14)
        ball(centre+Z*side*.032, .027, edge, 8)
    for s in (-1, 1):
        for k, radius in enumerate((.3, .245)):
            tube([v(s*.34-s*radius*cos(a), .19+radius*sin(a)*1.05, 0) for a in [pi*.5*i/6 for i in range(7)]],
                 .012, brass, 4)
            tube([v(s*.34-s*radius*cos(a), .83-radius*sin(a)*1.05, 0) for a in [pi*.5*i/6 for i in range(7)]],
                 .012, brass, 4)
        cuboid(v(s*.42, .5, 0), .11, .62, .022, enamel_teal)
        ball(v(s*.42, .5, .018), .028, gold, 8)
    commit("BalustradePanel", crease=.7)


def blossom(c, r, paint, facing):
    u = facing.orthogonal().normalized()
    w = facing.cross(u)
    for k in range(5):
        ray = radial(tau*k/5+c.x*7, u, w)
        side = facing.cross(ray)
        fan([c, c+ray*r*.62-side*r*.42, c+ray*r+facing*r*.22, c+ray*r*.62+side*r*.42], paint)
    ball(c+facing*r*.14, r*.2, gold, 6)


def leaf(a, b, width, paint):
    side = (b-a).cross(Z).normalized()*width
    mid = a.lerp(b, .5)+Z*width*.35
    fan([a, mid-side, b, mid+side], paint)


def flower_basket():
    """Hanging basket; the hook is at the origin and +Z faces the walk."""
    paints = [petal_pink, petal_gold, petal_violet, petal_pink]
    ring(v(0, -.02, 0), .045, .012, brass, Z, 16)
    bowl = v(0, -.62, 0)
    for i in range(3):
        ray = radial(tau*i/3+pi*.5, X, Z)
        tube([v(0, -.05, 0), bowl+ray*.3+Y*.02], .009, brass, 4)
    turn(bowl, Y, [(-.24, .02), (-.2, .15), (-.1, .26), (.0, .3), (.035, .31), (.04, .26)], walnut, 20)
    for y, r in ((.02, .31), (-.1, .265), (-.2, .155)):
        ring(bowl+Y*y, r, .014, brass, Y, 32)
    for i in range(12):
        ray = radial(tau*i/12, X, Z)
        tube([bowl+ray*r+Y*y for y, r in ((.02, .31), (-.1, .268), (-.2, .158), (-.24, .03))], .007, brass, 4)
    for i in range(46):
        a = tau*chance(i, 2)
        r = .34*sqrt(chance(i, 3))
        p = bowl+v(r*cos(a), .08+.2*(1-(r/.34)**2)+.05*chance(i, 4), r*sin(a))
        out = (p-bowl).normalized()
        leaf(bowl+Y*.02, p+out*.08, .055, leaf_green if i % 2 else leaf_dark)
        if i % 4:
            blossom(p, .072, paints[i % 4], (out+Z*.6).normalized())
    for i in range(9):
        a = tau*i/9+.2
        start = bowl+radial(a, X, Z)*.29+Y*.05
        drop = .28+.34*chance(i, 8)
        path = curve(start, start+radial(a, X, Z)*.16+Y*.02, start+radial(a, X, Z)*.18-Y*drop*.5,
                     start+radial(a, X, Z)*.14-Y*drop, 8)
        tube(path, .007, leaf_dark, 4)
        for k in range(2, 9, 2):
            tip = path[k]+v((chance(i, k)-.5)*.14, -.05, .03)
            leaf(path[k], tip, .032, leaf_green)
        blossom(path[-1]+Z*.02, .06, paints[(i+1) % 4], (radial(a, X, Z)+Z).normalized())
    commit("FlowerBasket", crease=1.2)


def garland():
    """A 2 m swag between two posts, tied with bows at both ends."""
    paints = [petal_pink, petal_gold, petal_violet]

    def path(t):
        return v(-1+2*t, -.34*(1-(2*t-1)**2), .02*sin(t*19))

    tube([path(i/24) for i in range(25)], .025, leaf_dark, 6)
    for i in range(72):
        t = (i+.5)/72
        p = path(t)
        a = i*2.39
        tip = p+v(.07*cos(a*1.7), .1*sin(a), .06+.05*cos(a))
        leaf(p, tip, .042, leaf_green if i % 3 else leaf_dark)
        if i % 4 == 1:
            blossom(p+v(0, .025*sin(a), .085), .062, paints[(i//4) % 3], Z)
    for t in (0, 1):
        p = path(t)+Z*.06
        for s in (-1, 1):
            fan([p, p+v(s*.14, .08, 0), p+v(s*.15, -.05, .01)], wine)
            tube([p, p+v(s*.04, -.14, .02), p+v(s*.09, -.3, .0)], .018, wine, 4)
        ball(p, .04, gold, 8)
    commit("FlowerGarland", crease=1.2)


def concourse():
    concourse_bench()
    balustrade()
    flower_basket()
    garland()
    export("express_concourse_kit")


# -------------------------------------------------------------- Aurora hamlet
def chalet(name, width, depth, storeys, pitch_rise):
    """Snow-roofed polar chalet; gable and lit windows face +Z, root at floor."""
    hw, hd = width*.5, depth*.5
    wall = .34+storeys*1.02
    cuboid(v(0, -.25, 0), width+.2, 1.2, depth+.2, chalet_stone)
    cuboid(v(0, (.3+wall)*.5, 0), width, wall-.3, depth, chalet_timber)
    peak = wall+pitch_rise
    for s in (-1, 1):
        fan([v(-hw, wall, s*hd), v(hw, wall, s*hd), v(0, peak, s*hd)][::s], chalet_timber)
    for y in [.42+i*.24 for i in range(int((wall-.42)/.24)+1)]:
        for s in (-1, 1):
            cuboid(v(0, y, s*(hd+.012)), width+.06, .04, .03, chalet_dark)
            cuboid(v(s*(hw+.012), y, 0), .03, .04, depth+.06, chalet_dark)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cuboid(v(sx*hw, (.3+wall)*.5, sz*hd), .15, wall-.2, .15, chalet_dark)
    # Thick drifted roof slabs with a soft rolled eave.
    over = .42
    for side in (-1, 1):
        eave = v(side*(hw+over), wall-over*pitch_rise/hw, 0)
        ridge = v(0, peak+.05, 0)
        rows = []
        for k in range(9):
            z = -hd-.36+(depth+.72)*k/8
            swell = .035*sin(k*2.3+side)
            rows.append([eave+Z*z, eave.lerp(ridge, .08)+v(0, .25+swell, z), eave.lerp(ridge, .5)+v(0, .2-swell, z),
                         ridge+v(0, .24+swell*.5, z), ridge+v(0, .0, z), eave.lerp(ridge, .5)+v(0, -.02, z)])
        sweep(rows if side > 0 else list(reversed(rows)), snow)
        tube([eave+v(0, .06, -hd-.36+(depth+.72)*k/12) for k in range(13)], .1, snow, 7)
        for k in range(9):
            z = -hd-.2+(depth+.4)*k/8
            turn(eave+v(0, -.02, z), -Y, [(0, .045), (.12+.3*chance(k, side), .004)], snow_shade, 5)
        for z in (-hd-.37, hd+.37):
            strut(eave+v(0, -.04, z), ridge+v(0, -.04, z), .12, .09, chalet_dark, Z)
    tube([v(0, peak+.27, -hd-.36+(depth+.72)*k/10) for k in range(11)], .14, snow, 8)
    # Lamplit windows with shutters, sills and drifts.
    def pane(x, y, w, h, z, normal=1):
        cuboid(v(x, y, z), w, h, .05, window_gold)
        for dx in (-w*.5, 0, w*.5):
            cuboid(v(x+dx, y, z+normal*.035), .045, h+.05, .03, chalet_dark)
        for dy in (-h*.5, 0, h*.5):
            cuboid(v(x, y+dy, z+normal*.038), w+.05, .045, .03, chalet_dark)
        cuboid(v(x, y-h*.5-.06, z+normal*.08), w+.2, .08, .18, chalet_dark)
        cuboid(v(x, y-h*.5-.0, z+normal*.09), w+.16, .055, .16, snow)
        for s in (-1, 1):
            cuboid(v(x+s*(w*.5+.13), y, z+normal*.01), .17, h, .045, pine_mid)

    for j in range(storeys):
        y = .9+j*1.02
        for i, x in enumerate((-.29*width, .29*width)):
            pane(x, y, .46, .56, hd+.02)
            pane(x, y, .46, .56, -hd-.02, -1)
        if j == 0:
            cuboid(v(0, .72, hd+.03), .5, .94, .06, chalet_dark)
            cuboid(v(0, .72, hd+.065), .38, .82, .02, walnut)
            ball(v(.13, .72, hd+.09), .035, palace_brass, 8)
            turn(v(0, 1.24, hd+.1), Y, [(0, .06), (.08, .09), (.16, .02)], window_gold, 8)
        else:
            cuboid(v(0, y-.42, hd+.22), width*.86, .09, .46, chalet_dark)
            cuboid(v(0, y-.02, hd+.42), width*.86, .07, .07, chalet_dark)
            cuboid(v(0, y+.035, hd+.42), width*.84, .05, .11, snow)
            for i in range(int(width*.86/.22)+1):
                cuboid(v(-width*.43+i*.22, y-.22, hd+.42), .07, .36, .04, chalet_timber)
    for side in (-1, 1):
        for z in (-hd*.45, hd*.45):
            cuboid(v(side*(hw+.02), .95, z), .05, .5, .44, window_gold)
            cuboid(v(side*(hw+.05), .95, z), .03, .56, .05, chalet_dark)
            cuboid(v(side*(hw+.05), .66, z), .1, .08, .56, snow)
    disk(v(0, wall+pitch_rise*.36, hd+.03), .2, .06, window_gold, Z, 20)
    ring(v(0, wall+pitch_rise*.36, hd+.07), .22, .035, chalet_dark, Z, 24)
    cuboid(v(0, wall+pitch_rise*.36, hd+.085), .4, .032, .02, chalet_dark)
    cuboid(v(0, wall+pitch_rise*.36, hd+.085), .032, .4, .02, chalet_dark)
    # Stone chimney with a snow cap and a curl of pale smoke beads.
    chimney = v(-width*.24, wall+pitch_rise*.75, -depth*.2)
    cuboid(chimney, .34, 1.1, .34, chalet_stone)
    cuboid(chimney+Y*.6, .44, .14, .44, snow)
    for i in range(5):
        ball(chimney+v(.04*i*i, .82+i*.27, .03*sin(i*2.0)*i), .08+.03*i, haze, 8)
    for i in range(7):
        a = tau*i/7+.4
        ball(v((hw+.12)*cos(a), .22, (hd+.12)*sin(a)), .34+.14*chance(i, width), snow, 8, .55)
    commit(name, crease=.6)


def pine(name, height, lean):
    """Snow-laden spruce of drooping, scalloped tiers; root at the origin."""
    turn(O, Y, [(-.5, .05*height), (.18*height, .035*height)], chalet_dark, 7)
    tiers = 5
    for j in range(tiers):
        f = j/tiers
        base = height*(.12+.7*f)
        radius = height*(.3-.22*f)
        top = base+height*(.26-.1*f)
        n = 14
        centre = v(lean*height*f*.06, 0, 0)
        def rim(i, scale, drop):
            a = tau*i/n+j*.7
            scallop = 1+.2*cos(a*9)*(1 if i % 2 == 0 else -.4)+.09*sin(a*5+j)
            return centre+v(cos(a)*radius*scale*scallop, base-drop*height*(1 if i % 2 == 0 else .25), sin(a)*radius*scale*scallop)
        outer = [rim(i, 1.0, .035) for i in range(n)]
        mid = [rim(i, .62, -.075+.02*f) for i in range(n)]
        cap = [rim(i, .2, -(top-base)/height*.82) for i in range(n)]
        for i in range(n):
            h = (i+1) % n
            add([outer[i], outer[h], mid[h], mid[i]], [(0, 3, 2, 1)], pine_mid if i % 3 == 0 else pine_deep)
            add([mid[i], mid[h], cap[h], cap[i]], [(0, 3, 2, 1)], snow if (i+j) % 5 else snow_shade)
        fan([centre+Y*base]+[outer[i] for i in range(n)]+[outer[0]], pine_deep)
        for i in range(0, n, 2):
            p = outer[i].lerp(mid[i], .28)+Y*.02*height
            ball(p, height*.025*(1.2-f*.4), snow, 5, .62)
        fan(cap, snow)
    turn(v(lean*height*.06, height*.9, 0), Y, [(0, height*.05), (height*.11, .004)], snow, 8)
    commit(name, crease=.75)


def hamlet():
    chalet("ChaletLodge", 3.5, 2.5, 2, 1.25)
    chalet("ChaletCabin", 2.7, 2.2, 1, 1.35)
    pine("SnowPineTall", 4.0, .6)
    pine("SnowPine", 3.0, -.5)
    pine("SnowPineYoung", 2.0, .3)
    export("aurora_hamlet_kit")


# ------------------------------------------------------------ Aurora glacier
def facet(rows, paint, jitter, seed, lock_low=None):
    """Flat-shaded crystal skin: jittered lattice split into uneven triangles."""
    n = len(rows[0])
    moved = []
    for j, row in enumerate(rows):
        out = []
        for i, p in enumerate(row):
            inside = 0 < i < n-1 and 0 < j < len(rows)-1
            out.append(jitter(p, j, i) if inside else p)
        moved.append(out)
    for j in range(len(rows)-1):
        for i in range(n-1):
            a, b, c, d = moved[j][i], moved[j][i+1], moved[j+1][i+1], moved[j+1][i]
            pick = chance(i*13+j, seed)
            split = ((a, b, c), (a, c, d)) if pick > .5 else ((a, b, d), (b, c, d))
            for k, tri in enumerate(split):
                centre = (tri[0]+tri[1]+tri[2])/3
                shade = rough(v(centre.x*.42+seed, centre.y*.42, centre.z*.42))+(chance(i*7+j*31+k, seed+2)-.5)*.16
                fan(list(tri), paint[2] if shade > .26 else (paint[1] if shade < -.14 else paint[0]))


def glacier():
    """A crystalline ice cave in pass-local space (x across, z along)."""
    half, pier, run, spring = 4.6, 2.4, 9.0, 7.7
    profile = [(0, .02), (.94, .08), (1.61, .44), (3.08, .60), (4.31, .52), (6.06, .36), (7.7, .12)]
    skin = (ice_clear, ice_deep, ice_bright)

    def radius_at(y):
        for (y0, r0), (y1, r1) in zip(profile, profile[1:]):
            if y <= y1:
                t = (y-y0)/(y1-y0)
                return r0+(r1-r0)*t*t*(3-2*t)
        return profile[-1][1]

    def inner(side, y, z):
        return max(4.62, half+radius_at(y)+.26*rough(v(side*3, y*.8, z*.7)))

    def outer(side, y, z):
        return min(6.95, half+pier-radius_at(y)*.55-.14-.32*abs(rough(v(side*5, y*.55, z*.55))))

    def vault_at(a, z, outside):
        side = sin(a)
        blend = (side+1)*.5
        width = outer if outside else inner
        reach = width(-1, spring, z)*(1-blend)+width(1, spring, z)*blend
        if outside:
            rise = 4.0+.55*sin(z*.62+1.1)+.6*rough(v(a*2.1, z*.7, 8))
        else:
            rise = 2.45+.2*sin(z*.85)+.3*rough(v(a*2.7, z*.8, 3))
        return v(reach*side, spring+rise*max(0, cos(a)), z)

    levels, stations = 12, 12
    for side in (-1, 1):
        start = 1.45 if side > 0 else 0.0
        ys = [spring*i/levels for i in range(levels+1)]
        zs = [start+(run-start)*k/stations for k in range(stations+1)]
        for outside in (False, True):
            width = outer if outside else inner
            rows = [[v(side*width(side, y, z), y, z) for z in zs] for y in ys]

            def jitter(p, j, i, outside=outside):
                push = (chance(j*17+i, side+outside*3)-.5)*.5
                x = abs(p.x)+push
                x = min(7.0, x) if outside else max(4.62, x)
                return v(side*x, p.y+(chance(j, i*3+1)-.5)*.3, p.z+(chance(i, j*5+2)-.5)*.34)

            facet(rows, skin, jitter, side*5+outside*11)
        for z, direction in ((start, -1), (run, 1)):
            rows = []
            for k in range(4):
                t = k/3
                rows.append([v(side*(inner(side, y, z)+(outer(side, y, z)-inner(side, y, z))*t), y,
                               z+direction*.34*sin(pi*t)) for y in ys])

            def bulge(p, j, i, direction=direction):
                return p+Z*direction*(chance(j*11+i, direction+4)-.4)*.42+Y*(chance(i, j+9)-.5)*.26

            facet(rows, skin, bulge, side*19+z)
    commit("BlueIcePiers", crease=.01)

    arc = [-pi/2+pi*i/22 for i in range(23)]
    zs = [run*k/12 for k in range(13)]
    for outside in (False, True):
        rows = [[vault_at(a, z, outside) for z in zs] for a in arc]

        def crystal(p, j, i, outside=outside):
            lift = (chance(j*23+i, outside+6)-.5)*.62
            y = p.y+lift
            return v(p.x, max(7.5 if not outside else 7.8, y), p.z+(chance(i, j*7+3)-.5)*.42)

        facet(rows, skin, crystal, 23+outside*7)
    for z, direction in ((0, -1), (run, 1)):
        rows = []
        for k in range(4):
            t = k/3
            rows.append([vault_at(a, z, False).lerp(vault_at(a, z, True), t)+Z*direction*.38*sin(pi*t) for a in arc])

        def bulge(p, j, i, direction=direction):
            return p+Z*direction*(chance(j*29+i, direction+8)-.4)*.46

        facet(rows, skin, bulge, 31+z)

    def shard(root, axis, length, r, paint):
        turn(root, axis, [(-.18, r*.9), (.04, r), (length*.55, r*.5), (length, .004)], paint, 5)

    # Crest crystals break the skyline along the crown of the vault.
    for i in range(44):
        a = -1.25+2.5*chance(i, 61)
        z = .4+8.2*chance(i, 63)
        root = vault_at(a, z, True)
        out = v(sin(a)*.9+(chance(i, 65)-.5)*.5, cos(a), (chance(i, 67)-.5)*.7).normalized()
        shard(root, out, .35+1.1*chance(i, 69)**2, .1+.2*chance(i, 71), ice_bright if i % 3 == 0 else ice_clear)
    commit("RimeVault", crease=.01)

    def drip(root, length, r, paint):
        turn(root, -Y, [(-.2, r*1.5), (.03, r), (length*.42, r*.55), (length*.48, r*.63), (length, .004)],
             paint, 5)

    for z, direction in ((0, -1), (run, 1)):
        for i in range(34):
            a = -1.24+2.48*(i+.6*chance(i, z))/34
            if chance(i, z+4) < .2:
                continue
            root = vault_at(a, z, False).lerp(vault_at(a, z, True), .16)+Z*direction*.26
            length = min(root.y-7.28, .26+1.3*chance(i, z+9)**2.2)
            drip(root, length, .065+.1*chance(i, z+2), ice_bright if i % 2 else ice_clear)
            if i % 3 == 0:
                side = root+v(.13, .02, direction*.04)
                drip(side, min(side.y-7.28, length*.55), .055, ice_clear)
    for i in range(40):
        a = -.95+1.9*chance(i, 41)
        root = vault_at(a, .7+7.6*chance(i, 43), False)+Y*.08
        drip(root, min(root.y-7.28, .22+.7*chance(i, 47)**2), .055+.085*chance(i, 53),
             ice_bright if i % 4 == 0 else ice_clear)
    commit("IceTeeth", crease=.01)
    export("aurora_glacier_arch")


# -------------------------------------------------------------- Aurora palace
def dormer():
    """Mansard dormer facing +Z, sill at the origin."""
    cuboid(v(0, .55, -.3), .92, 1.1, .6, palace_stone)
    for s in (-1, 1):
        cuboid(v(s*.39, .52, .05), .14, 1.06, .14, palace_brass)
    spring = .72
    opening = [v(-.28, .14, .02), v(.28, .14, .02)]+[v(cos(pi*i/10)*.28, spring+sin(pi*i/10)*.28, .02) for i in range(11)]
    fan(opening, window_gold)
    cuboid(v(0, .55, .05), .034, .84, .03, palace_brass)
    cuboid(v(0, .68, .05), .56, .034, .03, palace_brass)
    tube([v(cos(pi*i/12)*.33, spring+sin(pi*i/12)*.33, .08) for i in range(13)], .05, palace_brass, 6)
    hood = [v(cos(pi*i/10)*.56, .98+sin(pi*i/10)*.36, 0) for i in range(11)]
    grid([[p+Z*.2 for p in hood], [p-Z*.66 for p in hood]], palace_slate)
    tube([p+Z*.2 for p in hood], .055, palace_brass, 8)
    tube([p+Y*.04-Z*.1 for p in hood], .045, snow, 6)
    fan([p+Z*.14 for p in hood], palace_stone)
    ball(v(0, 1.43, .18), .08, palace_brass, 10)
    turn(v(0, 1.46, .18), Y, [(0, .035), (.24, .004)], palace_brass, 8)
    cuboid(v(0, .05, .1), 1.02, .12, .3, palace_stone)
    cuboid(v(0, .13, .12), .96, .05, .26, snow)
    commit("MansardDormer", crease=.6)


def pilaster():
    """A 3.6 m fluted brass pilaster standing on the origin, proud toward +Z."""
    cuboid(v(0, .14, .05), .5, .28, .22, palace_stone)
    cuboid(v(0, .35, .05), .42, .14, .18, palace_brass)
    cuboid(v(0, 1.8, .02), .32, 2.8, .1, palace_stone)
    for x in (-.11, 0, .11):
        cuboid(v(x, 1.72, .085), .045, 2.36, .045, palace_brass)
        ball(v(x, .54, .085), .026, palace_brass, 6)
        ball(v(x, 2.9, .085), .026, palace_brass, 6)
    cuboid(v(0, 3.08, .06), .38, .09, .17, palace_brass)
    for i in range(7):
        a = pi*i/6
        strut(v(0, 3.14, .12), v(cos(a)*.25, 3.14+sin(a)*.27, .12), .05, .035, palace_brass, Z)
    disk(v(0, 3.15, .14), .07, .05, window_gold, Z, 16)
    cuboid(v(0, 3.47, .07), .5, .1, .24, palace_stone)
    cuboid(v(0, 3.57, .08), .58, .08, .3, palace_brass)
    commit("BrassPilaster", crease=.6)


def cornice():
    """A 1 m run of stepped cornice with dentils, centred on the origin."""
    cuboid(v(0, -.17, .03), 1.0, .07, .1, palace_brass)
    for i in range(6):
        cuboid(v(-.417+i*.167, -.08, .09), .09, .12, .18, palace_stone)
    cuboid(v(0, .02, .1), 1.0, .09, .27, palace_stone)
    cuboid(v(0, .09, .13), 1.0, .06, .34, palace_brass)
    cuboid(v(0, .15, .11), 1.0, .07, .3, snow)
    commit("CorniceRun", crease=.6)


def grand_stair():
    """One sweeping balustrade in palace-local space, for the +x stair."""
    def step(t, edge_at):
        theta = t*pi*.5
        return v(1.24+(3.73+edge_at)*cos(theta), t*4.09, -.29-(2.655+edge_at)*sin(theta))

    for s in (-1, 1):
        rail_path = [step(i/36, s*.83)+Y*1.02 for i in range(37)]
        tube(rail_path, .075, palace_brass, 8)
        tube([p+Y*.055 for p in rail_path], .045, snow, 6)
        tube([step(i/36, s*.83)+Y*.14 for i in range(37)], .06, palace_stone, 6)
        for i in range(1, 36, 2):
            foot = step(i/36, s*.83)+Y*.16
            turn(foot, Y, [(0, .05), (.1, .038), (.3, .092), (.52, .036), (.74, .03), (.82, .055)],
                 palace_stone, 8)
        for t, size in ((0.0, 1.0), (.5, .72), (1.0, .88)):
            foot = step(t, s*.83)
            cuboid(foot+Y*.6*size, .26*size, 1.2*size, .26*size, palace_stone)
            cuboid(foot+Y*1.23*size, .36*size, .09, .36*size, palace_brass)
            turn(foot+Y*1.27*size, Y, [(0, .07), (.08, .14*size), (.2, .1*size), (.3, .02)], window_gold, 12)
    # Stepped plinth fanning out below the flight.
    for k in range(3):
        pts = [step(0, -.9-.0)+v(0, .07*(2-k), .14+.2*k), step(0, .9)+v(.12*k, .07*(2-k), .14+.2*k)]
        tube(pts, .06, palace_stone, 6)
    commit("GrandStairRail", crease=.6)


def palace_trim():
    dormer()
    pilaster()
    cornice()
    grand_stair()
    export("aurora_palace_trim")


BUILDERS = (gondola, palazzi, campanile, volcano, viaduct, kiln, chandelier,
            foundry_shells, express_shells, lotus, shuttle, concourse, hamlet,
            glacier, palace_trim)


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    wanted = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    for build in BUILDERS:
        if not wanted or build.__name__ in wanted:
            build()
            print("BUILT", build.__name__, flush=True)
