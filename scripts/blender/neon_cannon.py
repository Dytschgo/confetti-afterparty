"""The Neon Arena's encore cannon: twin brass barrels on a turntable.
Run: blender -b --factory-startup -P scripts/blender/neon_cannon.py

Mount stands on the crown of a curtain arch (y=0). Head turns about Y on top
of it. Cradle, Barrel and Coil share the trunnion as origin and point along
+Z. One Barrel and one Coil are placed at x=-TUBE and again at x=+TUBE.
"""
from math import cos, pi, sin, tau
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from finish_kit import FRONT, SIDE, UP, X, Y, Z, Kit, circle, dye, rounded, shade, turn_y, write

OUT = HERE.parents[1] / "assets/props/rebuild/neon_cannon.glb"
INK, BLACK, PLUM, NAVY, VELVET = map(dye, ("10112a30", "090a1430", "37153830", "232b5030", "a0174730"))
BRONZE, GOLD, GILT, STEEL, LACQUER = map(dye, ("b1652999", "efa54299", "ffdc8199", "a2bad499", "202143cf"))
HOT, WARM, WHITE = map(dye, ("fff6cff2", "ffb352f2", "ffffffff"))
TUBE = .31
DECK = .27
TRUNNION = .66
SIDES = (-1, 1)


def mount():
    k = Kit()
    # A corbelled collar: narrow on the arch, wide under the turntable.
    k.lathe((0, 0, 0), [(.0, -.07), (.33, -.07), (.335, .02), (.36, .05), (.45, .085), (.60, .115), (.66, .13),
                        (.69, .15), (.69, .21), (.66, .235), (.0, .235)],
            [BRONZE, INK, GOLD, INK, NAVY, NAVY, GOLD, GILT, GOLD, BRONZE], 40)
    k.lathe((0, .235, 0), [(.57, 0), (.57, .035), (.0, .035)], [BLACK, INK], 40)
    for i in range(16):
        a = tau*(i+.5)/16
        out = turn_y(a) @ FRONT
        k.socketed(turn_y(a) @ (0, .18, .688), .030, HOT, WARM, [GILT, BRONZE], out)
    return k


def head():
    k = Kit()
    k.lathe((0, 0, 0), [(0, 0), (.53, 0), (.55, .02), (.55, .07), (.51, .10), (0, .10)],
            [BRONZE, GOLD, GILT, GOLD, NAVY], 36)
    # Two stepped cheeks carry the trunnion. Their feet stay on the turntable.
    cheek = [(-.34, .08), (.34, .08), (.30, .24), (.17, .50), (.13, TRUNNION+.06), (.07, TRUNNION+.13),
             (-.07, TRUNNION+.13), (-.13, TRUNNION+.06), (-.17, .50), (-.30, .24)]
    inner = [(x*.72, .13+(y-.08)*.80) for x, y in cheek]
    for s in SIDES:
        x = s*(TUBE+.245)
        k.slab((x-s*.035, 0, 0), [(-z, y) for z, y in cheek], .07, LACQUER, .014, -Z, Y)
        k.rim((x, 0, 0), [(-z*s, y) for z, y in cheek], [(-.030, .001), (-.024, .012), (-.006, .012), (0, .001)],
              [GOLD, GILT, GOLD], -Z*s, Y)
        k.slab((x+s*.004, 0, 0), [(-z*s, y) for z, y in inner], .012, PLUM, .004, -Z*s, Y)
        k.star((x+s*.012, .30, 0), .115, .035, GILT, shade(GOLD, .8), -Z*s, Y)
        k.lathe((x-s*.08, TRUNNION, 0), [(.0, -.03), (.095, -.03), (.095, .10), (.075, .125), (.03, .135), (0, .135)],
                [STEEL, GOLD, GILT, GOLD, GILT], 20, SIDE if s > 0 else turn_y(pi) @ SIDE)
    # Compressed-air bottle across the back, with a brass valve and hose.
    k.lathe((-.36, .22, -.36), [(0, 0), (.06, .005), (.10, .05), (.105, .08), (.105, .30), (.112, .31), (.112, .35),
                               (.105, .36), (.105, .64), (.10, .67), (.06, .715), (0, .72)],
            [BRONZE, GOLD, VELVET, VELVET, VELVET, GOLD, GILT, GOLD, VELVET, VELVET, GOLD], 20, SIDE)
    for s in SIDES:
        k.box((s*.20, .14, -.34), (.06, .12, .16), BRONZE, .012)
    k.lathe((0, .325, -.36), [(.030, 0), (.030, .05), (.05, .055), (.05, .075), (0, .08)], [GOLD, GILT, GOLD, GILT], 12)
    return k


def cradle():
    k = Kit()
    k.lathe((-TUBE-.20, 0, 0), [(0, 0), (.055, 0), (.055, 2*TUBE+.40), (0, 2*TUBE+.40)], STEEL, 16, SIDE)
    k.box((0, -.215, .02), (2*TUBE+.12, .07, .52), LACQUER, .016)
    for s in SIDES:
        for z in (-.16, .20):
            # Collars the barrels slide through when they kick.
            k.ring((s*TUBE, 0, z), .205, .024, GOLD, 28, 8, FRONT)
        k.box((s*TUBE, -.20, .02), (.13, .08, .46), GOLD, .012)
    k.box((0, -.10, .02), (.07, .20, .34), BRONZE, .014)
    k.star((0, -.215, .283), .055, .02, GILT, GOLD)
    return k


def barrel():
    k = Kit()
    profile = [(0, -.66), (.045, -.655), (.062, -.62), (.045, -.585), (.05, -.565), (.13, -.53), (.172, -.47), (.18, -.43),
               (.18, -.37), (.168, -.36), (.166, .30), (.178, .31), (.178, .37), (.160, .38), (.158, .78),
               (.170, .80), (.176, .84), (.170, .87), (.180, .93), (.212, 1.02), (.262, 1.085), (.284, 1.10),
               (.284, 1.125), (.258, 1.125), (.205, 1.05), (.150, .96), (.135, .84), (.130, .55), (0, .55)]
    paints = [GILT, GILT, GOLD, GOLD, GOLD, LACQUER, GOLD, GILT, GOLD, LACQUER, GOLD, GILT, GOLD, LACQUER,
              GOLD, GILT, GOLD, GOLD, GOLD, GOLD, GILT, GILT, GILT, VELVET, VELVET, INK, BLACK, BLACK]
    k.lathe((0, 0, 0), profile, paints, 32, FRONT)
    for i in range(8):
        a = tau*i/8
        # Fluted ribs along the lacquer.
        d = X*cos(a)+Y*sin(a)
        k.tube([d*.168+Z*-.33, d*.168+Z*.27], .009, GILT, 6)
    return k


def coil():
    """Light rings between the bands. The game dims and charges their paint."""
    k = Kit()
    for z in (.45, .54, .63, .72):
        k.ring((0, 0, z), .164, .019, WHITE, 28, 8, FRONT)
    return k


if __name__ == "__main__":
    write(OUT, {"Mount": mount(), "Head": head(), "Cradle": cradle(), "Barrel": barrel(), "Coil": coil()})
