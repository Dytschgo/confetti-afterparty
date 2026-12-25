"""Ocean Terminal cargo ropeway: roof pylon, paper bales and the liner's boom.

    blender -b --factory-startup -noaudio --python-exit-code 1 \
        -P scripts/blender/ocean_ropeway.py

Same finish and dyes as polish_ocean.py. Bales hang from the cable at the origin.
"""
from math import cos, pi, sin, tau
from pathlib import Path
import random
import sys

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from finish_kit import X, Y, Z, UP, Kit, dye, looking, mix, shade, turn_x, turn_z, write  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets/props/rebuild/ocean_ropeway.glb"
NAVY, TEAL, RED = dye("153d61ff"), dye("118784ff"), dye("cf3833ff")
INK, IRON, OAK, CORD = dye("10263dff"), dye("304861ff"), dye("955032ff"), dye("eab778ff")
WHITE, IVORY = dye("fff9e9ff"), dye("ffebc9ff")
GOLD, BRASS, EDGE = dye("edaa46aa"), dye("b66b2faa"), dye("ffda86aa")
LAMP = dye("ffebaf30")
PAPER = [dye(c) for c in ("ff8fa6ff", "ffd071ff", "7fe0d2ff", "a9b4ffff", "ffe9cfff", "ff9d6bff", "8fd0ffff")]
SIDES = (-1, 1)
BALE = np.array((1.24, .90, 1.02))


def wheel(kit, at, r, axis, width=.10, spokes=6):
    """A grooved cable wheel."""
    frame = looking(axis)
    kit.lathe(at, [(r*.80, -width*.5), (r, -width*.5), (r*.90, -width*.12), (r*.90, width*.12), (r, width*.5),
                   (r*.80, width*.5), (r*.80, -width*.5)], [BRASS, GOLD, BRASS, INK, BRASS, GOLD, BRASS][:6], 28, frame)
    kit.lathe(at, [(0, -width*.7), (r*.20, -width*.7), (r*.20, width*.7), (0, width*.7)], GOLD, 14, frame)
    for i in range(spokes):
        d = frame @ np.array((cos(tau*i/spokes), 0, sin(tau*i/spokes)))
        kit.tube([np.asarray(at) + d*r*.16, np.asarray(at) + d*r*.84], width*.20, RED, 6)


def bale(hung):
    """Pressed confetti: uneven coloured sheets under four brass straps."""
    kit, rng = Kit(), random.Random(41)
    w, h, d = BALE
    base = -1.62 if hung else 0.0
    layers = 9
    for i in range(layers):
        k = .985 + .03*rng.random()
        paint = shade(PAPER[(i*3) % len(PAPER)], rng.uniform(.93, 1.04))
        kit.box((rng.uniform(-.012, .012), base + h*(i+.5)/layers, rng.uniform(-.012, .012)),
                (w*k, h/layers*1.04, d*k), paint, .022)
    # Loose corners of single sheets on the four sides.
    for i in range(26):
        s = SIDES[i % 2]
        y = base + h*rng.uniform(.08, .92)
        size = rng.uniform(.05, .10)
        paint = PAPER[rng.randrange(len(PAPER))]
        if i % 4 < 2:
            kit.box((rng.uniform(-.44, .44)*w, y, s*(d*.5+.010)), (size, size*.7, .012), paint, .003, turn_z(rng.uniform(-.6, .6)))
        else:
            kit.box((s*(w*.5+.010), y, rng.uniform(-.44, .44)*d), (.012, size*.7, size), paint, .003, turn_x(rng.uniform(-.6, .6)))
    for x in (-.33, .33):
        for y in (base-.004, base+h+.004):
            kit.box((x, y, 0), (.075, .022, d+.075), GOLD, .006)
        for s in SIDES:
            kit.box((x, base+h*.5, s*(d*.5+.030)), (.075, h+.03, .020), GOLD, .006)
            kit.box((x, base+h*.62, s*(d*.5+.048)), (.12, .10, .026), BRASS, .010)
    if not hung:
        return kit
    # Sling to a swivel hook, then the two-wheeled trolley on the cable.
    top = base + h
    for x in (-.33, .33):
        for s in SIDES:
            kit.tube([(x, top+.01, s*(d*.5+.02)), (x*.5, top+.24, s*.24), (0, -.36, 0)], .020, CORD, 6)
    kit.lathe((0, -.42, 0), [(0, 0), (.055, .02), (.070, .07), (.045, .12), (0, .13)], GOLD, 12)
    kit.box((0, -.17, 0), (.075, .32, .055), IRON, .014)
    kit.box((0, -.02, .062), (.56, .13, .026), NAVY, .010)
    kit.box((0, -.02, -.062), (.56, .13, .026), NAVY, .010)
    for x in (-.19, .19):
        wheel(kit, (x, .055, 0), .105, Z, .075, 4)
    return kit


def pylon():
    """Stands on the terminal roof. The cable leaves the big wheel toward +X."""
    kit = Kit()
    kit.box((0, .10, 0), (1.30, .20, 1.30), NAVY, .04)
    kit.box((0, .215, 0), (1.16, .035, 1.16), GOLD, .010)
    for x in SIDES:
        for z in SIDES:
            kit.bar((x*.46, .20, z*.46), (x*.13, 2.55, z*.24), .105, NAVY, .105)
            kit.lathe((x*.46, .22, z*.46), [(.11, 0), (.11, .04), (.075, .07), (0, .07)], BRASS, 12)
    # Lattice on all four faces.
    def leg(x, z, t):
        return np.array((x*(.46-.33*t), .20+2.35*t, z*(.46-.22*t)))
    for a, b in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
        for i, (t, u) in enumerate(((.03, .32), (.32, .60), (.60, .86))):
            p, q = (a, b) if i % 2 else (b, a)
            kit.bar(leg(*p, t), leg(*q, u), .045, GOLD, .045)
            kit.bar(leg(*a, u), leg(*b, u), .040, GOLD, .040)
    kit.box((0, 2.60, 0), (.46, .14, .72), NAVY, .03)
    for z in SIDES:
        kit.box((0, 2.86, z*.20), (.22, .52, .07), NAVY, .02)
        kit.lathe((0, 3.0, z*.24), [(0, 0), (.10, 0), (.10, .03), (0, .05)], EDGE, 14, looking(Z*z))
    wheel(kit, (0, 3.0, 0), .52, Z, .16, 8)
    # Winch house with a round window and a lamp for the harbour side.
    kit.box((-.10, .62, 0), (.62, .76, .60), RED, .05)
    kit.box((-.10, 1.03, 0), (.74, .07, .72), IVORY, .02)
    kit.lathe((.215, .66, 0), [(.17, 0), (.17, .02), (.13, .035), (0, .035)], [GOLD, GOLD, LAMP], 18, looking(X))
    kit.tube([(0, 3.14, -.20), (0, 3.72, -.20)], .022, GOLD, 8)
    kit.ball((0, 3.76, -.20), .065, LAMP, 12, 8)
    return kit


def boom():
    """Cargo boom on the liner's after deck. Heel at the origin, head at (2.0, 5.6, 0)."""
    kit = Kit()
    head = np.array((2.0, 5.6, 0))
    kit.lathe((0, 0, 0), [(.34, 0), (.34, .07), (.22, .12), (.20, .62), (.26, .66), (.26, .74), (0, .76)],
              [NAVY, GOLD, NAVY, BRASS, GOLD, BRASS], 20)
    path = [head*t + Y*(.62*(1-t)) for t in (0, .12, .5, .88, 1)]
    kit.tube(path, [.085, .115, .135, .10, .075], [WHITE, WHITE, WHITE, WHITE] and WHITE, 12)
    for t in (.12, .5, .88):
        p = head*t + Y*(.62*(1-t))
        kit.lathe(p, [(.10, -.05), (.16, -.05), (.16, .05), (.10, .05)], GOLD, 14, looking(head))
    # Post, stay and topping lift.
    kit.tube([(-.55, 0, 0), (-.55, 7.0, 0)], [.14, .09], WHITE, 12)
    kit.lathe((-.55, 7.0, 0), [(.11, 0), (.15, .03), (.11, .10), (0, .16)], GOLD, 12)
    kit.lathe((-.55, 0, 0), [(.24, 0), (.24, .08), (.15, .16)], [GOLD, NAVY], 14)
    kit.tube([(-.55, 6.9, 0), tuple(head + Y*.10)], .020, INK, 5)
    for z in SIDES:
        kit.tube([(-.55, 6.7, 0), (-1.5, .05, z*1.9)], .016, INK, 5)
    for z in SIDES:
        kit.box(head + Z*z*.075, (.20, .34, .025), NAVY, .010)
    wheel(kit, tuple(head), .15, Z, .10, 5)
    return kit


write(OUT, {"Pylon": pylon(), "Bale": bale(True), "Block": bale(False), "Boom": boom()})
