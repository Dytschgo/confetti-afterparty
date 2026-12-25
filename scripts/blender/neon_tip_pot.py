"""The Neon Arena's tip pot: a glass jar that hangs over the stage.
Run: blender -b --factory-startup -P scripts/blender/neon_tip_pot.py

Origin at the inside floor of the glass, +Z towards the crowd. Frame is all the
joinery, Glass the jar, Crown the heap of coins that rides on top of the gold
(its foot at y=0), Core one metre of gold below it, Coin one coin lying flat.
"""
from math import cos, pi, sin, tau
from pathlib import Path
import random
import sys

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from finish_kit import FRONT, UP, X, Y, Z, Kit, dye, looking, rounded, shade, turn_y, write

OUT = HERE.parents[1] / "assets/props/rebuild/neon_tip_pot.glb"
INK, PLUM, NAVY, VELVET = map(dye, ("10112a30", "37153830", "232b5030", "a0174730"))
BRONZE, GOLD, GILT, LACQUER = map(dye, ("b1652999", "efa54299", "ffdc8199", "202143cf"))
HOT, WARM = map(dye, ("fff6cff2", "ffb352f2"))
CYAN, PINK, WHITE = map(dye, ("4ceaffff", "ff438bff", "ffffffff"))
DEEP, COIN, SHINE = map(dye, ("a4500c99", "f5921499", "ffc23c99"))
R = .80      # Inside of the glass,
FULL = 1.45  # and how high the gold can stand.


def frame():
    k = Kit()
    # A stepped brass cup under the glass, with a pendant drop.
    k.lathe((0, 0, 0), [(0, -.46), (.05, -.45), (.10, -.38), (.05, -.31), (.16, -.28), (.34, -.25), (.62, -.17), (.84, -.08),
                        (.93, -.05), (.93, .03), (.89, .05), (.89, .11), (.845, .12)],
            [GILT, GOLD, GOLD, BRONZE, LACQUER, LACQUER, LACQUER, GOLD, GILT, GOLD, GILT, GOLD], 44)
    k.ring((0, .015, 0), .945, .028, PINK, 48, 8)
    # The mouth: a brass collar with lamps, open at the top.
    k.lathe((0, 1.92, 0), [(.70, -.02), (.80, -.02), (.86, .03), (.90, .10), (.90, .17), (.86, .20), (.86, .25), (.97, .33), (.97, .38),
                           (.90, .38), (.74, .26), (.70, .10), (.70, -.02)],
            [BRONZE, GOLD, GILT, GOLD, INK, GOLD, GILT, GOLD, GILT, VELVET, VELVET, VELVET], 44)
    for i in range(18):
        a = tau*(i+.5)/18
        k.socketed(turn_y(a) @ (0, 2.055, .905), .032, HOT, WARM, [GILT, BRONZE], turn_y(a) @ FRONT)
    k.ring((0, 2.315, 0), .985, .026, CYAN, 48, 8)
    # Four stays along the glass and the hangers above them.
    for i in range(4):
        a = tau*(i+.5)/4
        t = turn_y(a)
        k.tube([t @ (0, y, z) for y, z in ((.05, .92), (.30, .965), (1.0, .985), (1.65, .95), (1.98, .885))], .024, GOLD, 8)
        k.ball(t @ (0, 1.0, .985), .05, GILT, 12, 8)
        k.tube([t @ (0, 2.34, .93), t @ (0, 2.9, .60), t @ (0, 3.32, .12)], .022, GILT, 8)
    k.lathe((0, 3.30, 0), [(0, -.10), (.16, -.08), (.20, 0), (.13, .07), (.07, .12), (.05, .20), (0, .20)],
            [GOLD, GILT, GOLD, BRONZE, GOLD, GILT], 20)
    k.lathe((0, 3.48, 0), [(0, 0), (.028, 0), (.028, 9.5), (0, 9.5)], [BRONZE, BRONZE, BRONZE], 8)
    # The plate for the words hangs below, so it never hides the gold.
    plate = rounded(2.0, .92, .16, 4)
    k.slab((0, -.72, .80), plate, .07, LACQUER, .014)
    k.rim((0, -.72, .835), plate, [(-.055, .0), (-.045, .016), (-.012, .016), (0, 0)], [GOLD, GILT, GOLD])
    for s in (-1, 1):
        k.star((s*1.02, -.72, .84), .12, .05, GILT, shade(GOLD, .8))
        k.tube([(s*.62, -.02, .72), (s*.62, -.29, .80)], .026, GOLD, 8)
    k.star((0, 2.20, .99), .20, .06, GILT, shade(GOLD, .8))
    return k


def glass():
    k = Kit()
    k.lathe((0, 0, 0), [(.845, .10), (.90, .28), (.92, .60), (.92, 1.20), (.90, 1.50), (.84, 1.76), (.78, 1.92)], WHITE, 44)
    return k


def lay(k, at, axes, r=.135, h=.036):
    k.lathe(at, [(0, -h/2), (r*.93, -h/2), (r, -h*.28), (r, h*.28), (r*.93, h/2), (r*.74, h/2), (r*.70, h*.30), (0, h*.30)],
            [COIN, DEEP, COIN, DEEP, SHINE, DEEP, COIN], 14, axes)


def coin():
    k = Kit()
    lay(k, (0, 0, 0), UP)
    return k


def core():
    k = Kit()
    k.lathe((0, 0, 0), [(R*.90, 0), (R*.90, 1)], DEEP, 28)
    return k


def crown():
    k = Kit()
    rng = random.Random(6)
    k.lathe((0, 0, 0), [(R*.93, -.06), (R*.80, .04), (R*.45, .13), (0, .19)], DEEP, 28)
    for n, r in ((17, .70), (13, .52), (8, .33), (4, .15), (1, 0)):
        for i in range(n):
            a = tau*(i+rng.random()*.6)/n
            y = .20-.20*(r/.8)**1.4+rng.uniform(0, .035)
            tilt = looking((cos(a)*.45*r+rng.uniform(-.28, .28), 1, sin(a)*.45*r+rng.uniform(-.28, .28)))
            lay(k, (r*cos(a), y, r*sin(a)), tilt)
    return k


if __name__ == "__main__":
    write(OUT, {"Frame": frame(), "Glass": glass(), "Crown": crown(), "Core": core(), "Coin": coin()})
