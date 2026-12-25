"""The working parts of the Winter Garden: the juice press, the four springs
under the paper and the juice glass that clips to the vacuum.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -noaudio \
    --python-exit-code 1 -P scripts/blender/winter_works.py

Godot metres, +Y up, the press faces +Z. Moving parts are modelled round their
own pivot and placed by maps/winter/works.gd. Colours follow polish_winter.py:
the alpha is the finish index of maps/winter/craft.gd.
"""
from math import cos, pi, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Vector as V

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from polish_winter import (BRONZE, DEEP, EDGE, GOLD, GREENS, INK, IVORY, JADE, LAMP, MALACHITE, Paint,  # noqa: E402
                           bez, blade, ink, mix, shade, ship)
from hero_winter_ocean_tidal import UP, X, Z  # noqa: E402

JUICE = [ink("4fd68b"), ink("ff7aa6"), ink("ffa42e"), ink("8fe4ff")]
FROST = ink("e9f7ff")


def petal(k, base, out, up, length, width, col, lift=0.0, rows=5):
    """A cupped petal from its hinge."""
    side = out.cross(up).normalized()
    pts, faces, cols = [], [], []
    for i in range(rows + 1):
        t = i / rows
        w = width * (sin(pi * (.12 + .80 * t)) ** .7 if i < rows else .10)
        p = base + out * length * t + up * lift * t * t
        cup = up * w * .42
        c = mix(shade(col, .70), mix(col, ink("ffffff"), .35), t)
        pts += [p - side * w + cup, p, p + side * w + cup]
        cols += [c, shade(c, .86), c]
        if i:
            a = i * 3 - 3
            faces += [(a, a + 1, a + 4, a + 3), (a + 1, a + 2, a + 5, a + 4)]
    start = k.mark()
    k.poly(pts, faces, col)
    for i, c in enumerate(cols):
        k.over[start + i] = c


def badge(k, at, kind, r, front=Z, up=UP):
    """The mark of each juice: two leaves, a rose, a cut orange, a crystal."""
    side = up.cross(front).normalized()
    at = V(at)

    def on(x, y, z=0.0):
        return at + side * x * r + up * y * r + front * z * r
    if kind == 0:
        for s in (-1, 1):
            d = (up * .9 + side * s * .75).normalized()
            petal(k, on(-s * .10, -.55), d, front, r * 1.25, r * .34, shade(JUICE[0], .92), .06 * r, 4)
        k.tube([on(0, -.85, .05), on(0, -.35, .12)], r * .06, GREENS[0], 5)
    elif kind == 1:
        for ring, (n, reach, w) in enumerate(((6, .88, .40), (5, .58, .30), (3, .30, .20))):
            for i in range(n):
                a = tau * i / n + ring * .5
                d = side * cos(a) + up * sin(a)
                petal(k, on(0, 0, .06 + .13 * ring), d, front, r * reach, r * w,
                      shade(JUICE[1], 1 - .10 * ring), r * (.05 + .16 * ring), 3)
        k.ellipsoid(on(0, 0, .45), (r * .13,) * 3, GOLD, 8, 5)
    elif kind == 2:
        k.turned(on(0, 0), [(r * .90, 0, JUICE[2]), (r * .92, r * .10, shade(JUICE[2], .92)), (r * .80, r * .16, IVORY),
                            (r * .74, r * .16, IVORY), (0, r * .16, IVORY)], 24, front)
        for i in range(8):
            a = tau * (i + .5) / 8
            d, s = side * cos(a) + up * sin(a), -side * sin(a) + up * cos(a)
            tip, far = on(0, 0, .17) + d * r * .12, on(0, 0, .17) + d * r * .70
            k.poly([tip, far - s * r * .22, far + d * r * .05, far + s * r * .22, on(0, 0, .25) + d * r * .45],
                   [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], mix(JUICE[2], ink("ffd27a"), .3 * (i % 2)))
    else:
        for i in range(6):
            a = tau * i / 6 + pi / 6
            d = side * cos(a) + up * sin(a)
            k.bar(on(0, 0, .08), on(0, 0, .08) + d * r * .92, r * .13, r * .13, FROST, front)
            for reach in (.42, .68):
                for s in (-1, 1):
                    b = a + s * pi / 3.4
                    start = on(0, 0, .08) + d * r * reach
                    k.bar(start, start + (side * cos(b) + up * sin(b)) * r * .27, r * .09, r * .10, JUICE[3], front)
        k.ellipsoid(on(0, 0, .10), (r * .17,) * 3, JUICE[3], 6, 4)


def winter_juice_press():
    k = Paint()
    # Plinth and marble counter. The footprint is 2.40 x 1.30.
    k.block((0, .06, 0), (2.36, .12, 1.26), DEEP, .02)
    k.block((0, .135, 0), (2.30, .034, 1.20), GOLD, .010)
    k.block((0, .49, 0), (2.18, .70, 1.08), JADE, .03)
    k.block((0, .845, 0), (2.28, .046, 1.18), GOLD, .014)
    k.block((0, .895, 0), (2.40, .060, 1.30), IVORY, .022)
    # Fluted quarter columns on the corners.
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = V((sx * 1.075, .15, sz * .525))
            k.turned(c, [(.074, 0, GOLD), (.074, .04, GOLD), (.054, .05, MALACHITE), (.054, .62, GOLD),
                         (.074, .635, GOLD), (.074, .675, GOLD), (0, .675, GOLD)], 12)
            for i in range(8):
                a = tau * i / 8
                d = V((cos(a), 0, sin(a))) * .055
                k.tube([c + d + UP * .06, c + d + UP * .61], .009, EDGE, 4, caps=False)
    # Four enamel medallions name the juices; reeds fill the panels between.
    for i, x in enumerate((-.86, -.52, .52, .86)):
        k.turned((x, .49, .54), [(.158, 0, GOLD), (.158, .022, EDGE), (.136, .030, INK), (0, .030, INK)], 28, Z)
        badge(k, (x, .49, .572), i, .098)
    k.block((0, .52, .545), (.62, .30, .03), GOLD, .012)
    k.block((0, .52, .556), (.58, .26, .03), INK, .008)
    for side in (-1, 1):
        for j in range(17):
            x = -1.0 + 2.0 * j / 16
            k.block((x, .49, side * -.545) if side > 0 else (x, .245, .545), (.038, .56 if side > 0 else .05, .020),
                    MALACHITE if j % 2 else GOLD, .006)
        for j in range(8):
            k.block((side * 1.095, .49, -.42 + .12 * j), (.020, .56, .038), MALACHITE if j % 2 else GOLD, .006)

    # The press frame: two turned columns and a crown beam.
    y = .925
    for s in (-1, 1):
        k.turned((s * .36, y, 0), [(.082, 0, GOLD), (.082, .035, EDGE), (.050, .055, JADE), (.040, .50, GOLD),
                                   (.056, .515, GOLD), (.056, .545, GOLD), (.040, .56, JADE), (.046, 1.08, GOLD),
                                   (.078, 1.10, EDGE), (.078, 1.13, GOLD), (0, 1.13, GOLD)], 16)
    k.block((0, 2.09, 0), (.96, .090, .15), JADE, .02)
    k.block((0, 2.145, 0), (1.02, .030, .18), GOLD, .010)
    k.block((0, 2.035, 0), (.98, .026, .17), GOLD, .008)
    k.turned((0, 2.02, 0), [(.075, 0, GOLD), (.095, .03, EDGE), (.095, .13, GOLD), (.070, .17, GOLD), (0, .17, GOLD)], 18)
    for s in (-1, 1):
        k.tube(bez(V((s * .36, 1.80, 0)), V((s * .36, 1.98, 0)), V((s * .30, 2.02, 0)), V((s * .16, 2.03, 0)), 8), .014, GOLD, 6)
        k.turned((s * .48, 2.155, 0), [(.030, 0, GOLD), (.044, .035, EDGE), (.030, .07, GOLD), (0, .105, GOLD)], 10)

    # The slatted basket with fruit heaped in it, and the spout to the front.
    k.turned((0, y, 0), [(.31, 0, GOLD), (.33, .02, EDGE), (.33, .05, BRONZE), (.26, .055, BRONZE), (0, .055, BRONZE)], 28)
    for i in range(18):
        a = tau * i / 18
        d = V((cos(a), 0, sin(a)))
        k.bar(d * .235 + UP * (y + .05), d * .245 + UP * (y + .43), .050, .020, GOLD if i % 2 else MALACHITE, d)
    for h, r in ((.12, .252), (.40, .260)):
        k.torus((0, y + h, 0), r, .013, EDGE, UP, 28, 6)
    for i in range(16):
        a, r = i * 2.4, .055 * (i ** .5)
        kind = i % 4
        c = V((cos(a) * r, y + .40 + .045 * (1 - r / .22), sin(a) * r))
        k.ellipsoid(c, (.060, .056, .060), (GREENS[2], JUICE[1], JUICE[2], FROST)[kind], 9, 6)
    k.tube(bez(V((0, y + .07, .27)), V((0, y + .09, .40)), V((0, y + .30, .40)), V((0, y + .34, .47)), 8)
           + [V((0, y + .33, .50)), V((0, y + .29, .505))], [.030] * 9 + [.027, .024], GOLD, 10)
    k.torus((0, y + .29, .505), .026, .007, EDGE, UP, 14, 5)
    k.turned((0, y, .50), [(.110, 0, GOLD), (.112, .012, EDGE), (.095, .016, INK), (0, .016, INK)], 24)

    # Jar seats, lids and the pipes that carry each sap to the basket.
    for i, x in enumerate((-.94, -.62, .62, .94)):
        s = 1 if x > 0 else -1
        k.turned((x, y, -.02), [(.150, 0, GOLD), (.154, .02, EDGE), (.140, .045, BRONZE), (.128, .05, INK), (0, .05, INK)], 22)
        k.turned((x, y + .66, -.02), [(.128, 0, BRONZE), (.142, .008, GOLD), (.142, .036, EDGE), (.090, .062, GOLD),
                                      (.034, .072, GOLD), (.030, .12, GOLD), (0, .12, GOLD)], 22)
        for q in range(3):
            a = tau * q / 3 + .5
            d = V((cos(a) * .138, 0, sin(a) * .138))
            k.tube([V((x, y + .03, -.02)) + d, V((x, y + .67, -.02)) + d], .008, GOLD, 5, caps=False)
        back = -.20 - .07 * (abs(x) > .7)
        k.tube([V((x, y + .77, -.02))] + bez(V((x, y + .80, -.04)), V((x, y + .92, back)), V((x - s * .10, y + .92, back)),
                                              V((x - s * .22, y + .80, back)), 8)
               + bez(V((s * .36, y + .56, back)), V((s * .28, y + .46, back)), V((s * .20, y + .42, -.18)),
                     V((s * .15, y + .36, -.17)), 6), .017, mix(BRONZE, JUICE[i], .30), 8)
    body = k.build("PressBody", sharp=40)

    k = Paint()
    for x in (-.94, -.62, .62, .94):
        k.lathe((x, y + .045, -.02), [(.122, 0), (.126, .02), (.126, .56), (.118, .60), (.112, .62)], FROST, 22)
    glass = k.build("PressGlass", sharp=0)

    # Hand wheel: eight spokes, a grip knob on every other one.
    k = Paint()
    k.torus((0, 0, 0), .40, .024, GOLD, UP, 40, 8)
    k.torus((0, 0, 0), .345, .010, EDGE, UP, 36, 6)
    k.turned((0, -.05, 0), [(.075, 0, GOLD), (.085, .03, EDGE), (.085, .08, GOLD), (.050, .11, JADE), (.060, .16, MALACHITE),
                            (.036, .22, GOLD), (0, .25, GOLD)], 16)
    for i in range(8):
        a = tau * i / 8
        d = V((cos(a), 0, sin(a)))
        k.tube([d * .07, d * .22 + UP * .014, d * .39], [.018, .013, .016], GOLD if i % 2 else JADE, 7, caps=False)
        if i % 2 == 0:
            k.turned(d * .40, [(.013, .01, GOLD), (.016, .05, BRONZE), (.027, .075, IVORY), (.029, .11, IVORY), (0, .135, IVORY)], 10)
    wheel = k.build("PressWheel", sharp=40)

    # Screw and plate. The origin is the underside of the plate.
    k = Paint()
    k.turned((0, 0, 0), [(.195, 0, BRONZE), (.205, .012, GOLD), (.205, .045, EDGE), (.13, .06, GOLD), (.070, .11, GOLD),
                         (.034, .13, GOLD), (.034, .95, GOLD), (0, .95, GOLD)], 24)
    turns, n = 15, 12
    path = [V((cos(tau * i / n) * .036, .14 + .80 * i / (turns * n), sin(tau * i / n) * .036)) for i in range(turns * n + 1)]
    k.tube(path, .008, EDGE, 4, caps=False)
    head = k.build("PressHead", sharp=40)
    ship("winter_juice_press", [body, glass, wheel, head], {
        "PressBody": ((-1.201, 0, -.651), (1.201, 2.27, .651), 30000), "PressGlass": ((-1.1, .9, -.2), (1.1, 1.6, .2), 900),
        "PressWheel": ((-.45, -.06, -.45), (.45, .21, .45), 3500), "PressHead": ((-.21, 0, -.21), (.21, .96, .21), 2600)})


def winter_spring():
    k = Paint()
    # A flush bronze grate the player can walk over.
    k.turned((0, 0, 0), [(.66, .002, BRONZE), (.64, .022, GOLD), (.58, .026, EDGE), (.56, .012, INK), (.40, .008, INK)], 48)
    k.turned((0, 0, 0), [(.40, .010, GOLD), (.385, .024, EDGE), (.36, .024, GOLD), (.35, .010, DEEP), (.16, .008, DEEP)], 40)
    for i in range(16):
        a = tau * i / 16
        d, s = V((cos(a), 0, sin(a))), V((-sin(a), 0, cos(a)))
        k.poly([d * .41 + UP * .020, d * .485 - s * .050 + UP * .020, d * .565 + UP * .020, d * .485 + s * .050 + UP * .020],
               [(0, 3, 2, 1)], GOLD if i % 2 else MALACHITE, False)
        k.bar(d * .17 + UP * .014, d * .36 + UP * .014, .016, .014, GOLD, UP)
    k.turned((0, 0, 0), [(.17, .006, GOLD), (.165, .034, EDGE), (.12, .040, GOLD), (.10, .030, INK), (0, .028, INK)], 28)
    parts = [k.build("SpringGrate", sharp=40)]
    limits = {"SpringGrate": ((-.67, 0, -.67), (.67, .05, .67), 2600)}
    # One petal per juice; the hinge is the origin and it opens along +Z.
    for i, col in enumerate(JUICE):
        k = Paint()
        petal(k, V((0, 0, 0)), Z, UP, .24, .075, mix(col, ink("ffffff"), .28), .05, 6)
        petal(k, V((0, .006, 0)), Z, UP, .16, .040, mix(col, ink("fff2bc"), .55), .05, 4)
        parts.append(k.build(f"SpringPetal{i}", sharp=0))
        limits[f"SpringPetal{i}"] = ((-.09, -.001, 0), (.09, .12, .25), 60)
    ship("winter_spring", parts, limits)


def winter_juice_glass():
    """Clips to the vacuum. Y runs along the glass, 0.20 between the caps."""
    k = Paint()
    for y, s in ((0, 1), (.20, -1)):
        k.turned((0, y, 0), [(.040, -.030 * s, BRONZE), (.066, -.022 * s, GOLD), (.072, -.004 * s, EDGE), (.068, .012 * s, GOLD),
                             (.058, .016 * s, INK), (0, .016 * s, INK)][::s], 22)
    for i in range(3):
        a = tau * i / 3 + pi / 2
        d = V((cos(a) * .066, 0, sin(a) * .066))
        k.tube([d, d + UP * .10 + d * .10, d + UP * .20], .0065, GOLD, 6, caps=False)
    k.torus((0, .10, 0), .0735, .0045, EDGE, UP, 26, 5)
    # The saddle that clamps it to the machine, and the hose into the crown.
    k.block((0, .10, -.088), (.060, .150, .022), JADE, .008)
    k.block((0, .10, -.102), (.080, .050, .020), GOLD, .008)
    k.tube(bez(V((0, -.03, 0)), V((0, -.085, 0)), V((0, -.085, -.10)), V((0, -.02, -.105)), 9), .012, BRONZE, 8)
    frame = k.build("GlassFrame", sharp=40)
    k = Paint()
    k.lathe((0, 0, 0), [(.052, .010), (.060, .03), (.063, .10), (.060, .17), (.052, .190)], FROST, 22)
    bulb = k.build("GlassBulb", sharp=0)
    parts, limits = [frame, bulb], {"GlassFrame": ((-.09, -.1, -.13), (.09, .24, .09), 2600),
                                    "GlassBulb": ((-.07, 0, -.07), (.07, .2, .07), 300)}
    for i in range(4):
        k = Paint()
        badge(k, (0, 0, 0), i, .085, UP, Z)
        k.turned((0, -.030, 0), [(.012, 0, GOLD), (.012, .034, GOLD), (0, .036, GOLD)], 8)
        parts.append(k.build(f"GlassCharm{i}", sharp=30))
        limits[f"GlassCharm{i}"] = ((-.12, -.04, -.12), (.12, .09, .12), 1500)
    ship("winter_juice_glass", parts, limits)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for build in (winter_juice_press, winter_spring, winter_juice_glass):
        build()
