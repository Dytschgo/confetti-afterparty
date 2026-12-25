"""The After Hours' lights that come on as the floor clears. Blender 5.3 -b --factory-startup
-noaudio --python-exit-code 1 -P scripts/blender/club_lights.py

Same kit and conventions as lobby_morning.py. Glowing parts are drawn by
game/campaign/club_lights.gdshader, which lights each instance on its own.
"""
from math import cos, pi, sin, tau
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import polish_hotel as hotel
from polish_hotel import (ENAMEL, GILT, GILT_DARK, GILT_LIGHT, GLOW, Ink, MATTE, METAL, Part, UP, clipped, flat, fresh,
                          inset, moulding, rounded)

LENS = Ink("ffffff", GLOW)
STEEL, BLACK = Ink("56656c", METAL), Ink("1b2328", ENAMEL)


def strip():
    """One stage section: two glass tubes over the fascia channels, brass saddles."""
    p = Part("StageStrip")
    for y in (.401, .158):
        p.tube([(-.93, y, .893), (.93, y, .893)], .017, LENS, 10)
        for x in (-.945, -.32, .32, .945):
            p.tube([(x - .022, y, .893), (x + .022, y, .893)], .024, GILT, 12)
    p.build()


def ring():
    """Glass ring round one woofer, in front of the grille ribs."""
    p = Part("WooferRing")
    with p.at(0, 0, .364):
        p.ring(.292, .0125, 0, LENS, 40, 8)
        for i in range(4):
            a = tau * (i + .5) / 4
            p.dome(cos(a) * .292, sin(a) * .292, -.004, .022, .020, GILT, 12, 3)
    p.build()


def head():
    """A theatre lamp on its yoke. The lens looks down +Z of its own part."""
    p = Part("LampYoke")
    with p.at(0, 0, 0, pitch=UP):
        p.lathe([(.0, .0), (.115, 0), (.115, -.035), (.080, -.050), (.034, -.056), (.034, -.13), (0, -.13)][::-1], GILT, 24)
    for s in (-1, 1):
        p.tube([(0, -.12, 0), (s * .11, -.14, 0), (s * .165, -.20, 0), (s * .168, -.34, 0)], .015, GILT_DARK, 8)
        p.ball((s * .166, -.34, 0), .034, GILT_LIGHT, 12, 8)
    p.build()
    p = Part("LampHead")
    p.lathe([(0, -.17), (.055, -.165), (.095, -.13), (.112, -.07), (.118, .05), (.138, .11), (.148, .17), (.150, .20),
             (.138, .20), (.128, .168)], BLACK, 28, bands={4: GILT, 6: GILT_LIGHT, 7: GILT_LIGHT})
    p.lathe([(.129, .165), (.10, .178), (.05, .186), (0, .188)], LENS, 28)
    for i in range(3):
        p.ring(.120, .006, -.045 + i * .032, STEEL, 28, 6)
    p.build()


def shoe(p, side):
    """The sole of a dancing shoe: a tapered forefoot and a separate heel."""
    outline = [(-.052, -.02), (-.072, .06), (-.074, .13), (-.050, .20), (-.004, .236), (.040, .206), (.062, .14), (.058, .05), (.036, -.02)]
    fine = []
    n = len(outline)
    for i in range(n):  # one round of corner cutting, twice, makes the leather edge
        a, b = outline[i], outline[(i + 1) % n]
        fine += [(a[0] * .75 + b[0] * .25, a[1] * .75 + b[1] * .25), (a[0] * .25 + b[0] * .75, a[1] * .25 + b[1] * .75)]
    heel = [(.044 * cos(tau * i / 18), -.115 + (.056 if sin(tau * i / 18) < 0 else .040) * sin(tau * i / 18)) for i in range(18)]
    for path in (fine[::-1], heel):
        path = [(x * side, y) for x, y in path]
        flat(p, path if side > 0 else path[::-1], 0, LENS)


def tiles():
    p = Part("TileFrame")
    # Built lying down: Z of the drawing is up in the room.
    with p.at(pitch=UP):
        moulding(p, rounded(.86, .86, .03, 4), [(0, 0), (.004, .0085), (.024, .0095), (.030, .0055)], [GILT_DARK, GILT_LIGHT, GILT])
        for sx in (-1, 1):
            for sy in (-1, 1):
                c = [(sx * .352 + x, sy * .352 + y) for x, y in clipped(.052, .052, .018)]
                flat(p, c, .0072, GILT)
    p.build(smooth=False)
    p = Part("TileGlass")
    with p.at(pitch=UP):
        flat(p, rounded(.80, .80, .02, 4), .0056, LENS)
    p.build(smooth=False)
    for name, side in (("ShoeLeft", 1), ("ShoeRight", -1)):
        p = Part(name)
        with p.at(0, .0070, 0, pitch=UP):
            shoe(p, side)
        for i, f in enumerate(p.faces):
            n = (p.verts[f[1]] - p.verts[f[0]]).cross(p.verts[f[2]] - p.verts[f[1]])
            if n.y < 0:
                p.faces[i] = f[::-1]
        p.build(smooth=False)


def main():
    fresh()
    strip()
    ring()
    head()
    tiles()
    hotel.export("club_lights")


if __name__ == "__main__":
    main()
