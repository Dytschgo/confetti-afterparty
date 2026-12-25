"""Velvet window curtains, their brass holdbacks and the engraved story plates of
the Sunrise Ballroom. Run with Blender 5.3 headless:

  blender --background --python-exit-code 1 --python scripts/blender/ballroom_morning.py

Same ink system as polish_hotel.py: COLOR is the sRGB tint, UV.x the finish.
curtain.gdshader gathers the panel towards x = 0, so it is modelled drawn shut.
"""
import sys
from math import cos, pi, sin, tau
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from polish_hotel import ENAMEL, GLOW, MATTE, METAL, Ink, Part, export, fresh  # noqa: E402

VELVET = Ink("9c2233", MATTE)
LINING = Ink("6d1628", MATTE)
BULLION = Ink("e0a44e", METAL)
BRASS = Ink("dca659", METAL)
LIGHT = Ink("f3cf8b", METAL)
FIELD = Ink("142a33", ENAMEL)

WIDTH, FOOT, HEAD = 1.70, 0.07, 6.94
PLEATS = 11


def panel():
    """Half a pair. x = 0 stands at the post, x = WIDTH at the middle of the bay."""
    p = Part("Curtain")
    cols, rows = PLEATS * 6, 14
    heights = [FOOT, FOOT + .09, FOOT + .16] + [FOOT + .16 + (HEAD - FOOT - .16) * k / (rows - 2) for k in range(1, rows - 1)]

    def at(i, y):
        t = i / cols
        phase = tau * PLEATS * t
        drop = 1 - (y - FOOT) / (HEAD - FOOT)
        depth = (.022 + .030 * drop) * (1 + .18 * sin(2.3 * t * tau + 1.0))
        z = .165 + depth * sin(phase) + .006 * sin(phase * 2 + 1.1) * drop
        return (t * WIDTH + .010 * cos(phase) * drop, y, z)

    verts = [at(i, y) for y in heights for i in range(cols + 1)]
    n = cols + 1
    p.add(verts, [], VELVET)
    for r in range(len(heights) - 1):
        for i in range(cols):
            braid = i >= cols - 2 or r == 1
            fringe = r == 0
            ink = BULLION if braid or (fringe and i % 2 == 0) else LINING if fringe else VELVET
            p.faces.append((r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i))
            p.inks.append(ink)
    return p


def holdback():
    """A brass arm from the post round the front of the gathered velvet."""
    p = Part("Holdback")
    y = 1.94
    p.tube([(-.035, y, .10), (-.035, y, .26), (-.020, y, .315), (.03, y - .004, .345), (.16, y - .012, .352),
            (.29, y - .02, .338), (.345, y - .024, .305)], [.015, .015, .016, .017, .017, .015, .011], BRASS, 10)
    p.ball((.35, y - .024, .30), .024, LIGHT, 14, 8)
    with p.at(.15, y - .012, .362):
        p.lathe([(.060, 0), (.063, .008), (.050, .015), (.044, .011), (.026, .013), (.020, .026), (0, .031)], BRASS, 24,
                bands={1: LIGHT, 4: LIGHT})
        for k in range(12):
            a = tau * k / 12
            p.tube([(.026 * cos(a), .026 * sin(a), .015), (.043 * cos(a), .043 * sin(a), .013)], .0032, LIGHT, 5)
    with p.at(-.035, y, .094):
        p.lathe([(.040, 0), (.040, .010), (.030, .018), (.016, .018)], BRASS, 20)
    return p


def mirrored(source, name):
    """The same piece for the other post, with its faces turned the right way."""
    p = Part(name)
    p.verts = [type(v)((-v.x, v.y, v.z)) for v in source.verts]
    p.faces = [tuple(reversed(f)) for f in source.faces]
    p.inks = list(source.inks)
    return p


def plate():
    """The wall plate beside a picture. Godot sets the lettering 3 mm above it."""
    p = Part("Plate")
    w, h = .70, .84
    p.plate(0, 0, w, h, -.105, .020, .030, BRASS, .006, n=5)
    p.plate(0, 0, w - .050, h - .050, .019, .022, .020, FIELD, .001, n=4)
    for s in (-1, 1):
        for v in (-1, 1):
            p.bolt(s * (w / 2 - .046), v * (h / 2 - .046), .022, .0085, LIGHT, Ink("5b4020", MATTE), .6 * s * v)
    # A fine rule under the title, with a small rising sun in the middle.
    p.plate(-.145, .158, .20, .0045, .021, .0245, .002, LIGHT, .001, n=2)
    p.plate(.145, .158, .20, .0045, .021, .0245, .002, LIGHT, .001, n=2)
    for k in range(5):
        a = pi * (k + .5) / 5
        p.tube([(.013 * cos(a), .152 + .013 * sin(a), .0235), (.031 * cos(a), .152 + .031 * sin(a), .0235)], .0024, LIGHT, 5)
    return p


if __name__ == "__main__":
    fresh()
    for part in (panel(), holdback(), mirrored(holdback(), "HoldbackRight"), plate()):
        part.build(angle=60 if part.name == "Curtain" else 34)
    export("ballroom_morning")
