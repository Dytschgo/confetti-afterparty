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
from polish_hotel import ENAMEL, MATTE, METAL, Ink, Part, export, flat, fresh, moulding, rounded  # noqa: E402

VELVET = Ink("9c2233", MATTE)
LINING = Ink("6d1628", MATTE)
BULLION = Ink("e0a44e", METAL)
BRASS = Ink("dca659", METAL)
LIGHT = Ink("f3cf8b", METAL)
FIELD = Ink("142a33", ENAMEL)
SHADOW = Ink("86502d", METAL)
GARNET = Ink("a62c35", ENAMEL)

WIDTH, FOOT, HEAD = 1.70, 0.07, 6.94
PLEATS = 9


def panel():
    """Half a pair. x = 0 stands at the post, x = WIDTH at the middle of the bay."""
    p = Part("Curtain")
    cols = PLEATS * 6
    # Weave the braid into the panel itself. Even gathered to 18.5% width,
    # there is no overlay for the shader to peel away from the folds.
    for i in range(cols + 1):
        t = i / cols
        phase = tau * PLEATS * t
        hem = .32 + .11 * (.5 + .5 * cos(3 * tau * t))
        swag = 4.56 + .88 * (2*t - 1)**2 + .25*t
        # Opposite halves meet in a pointed lozenge at the leading edge.
        rise = max(0, 1 - (cols - i) / 12) * .63
        heights = [FOOT + .016 * (1 - cos(phase)), .158, .211, hem, hem+.035,
                   1.25, 1.40, 1.58, 1.76, 1.91, 2.33,
                   3.14-rise, 3.19-rise, 3.23+rise, 3.28+rise,
                   swag-.145, swag-.115, swag, swag+.058, HEAD]
        column = []
        for y in heights:
            drop = (HEAD - y) / (HEAD - FOOT)
            depth = (.024 + .028 * drop) * (1 + .15 * sin(2.3 * t * tau + 1.0))
            z = .165 + depth * sin(phase) + .005 * sin(phase * 2 + 1.1) * drop
            # Clear the return-wall sconce in the corner bay and the bronze
            # hub at the head of the window without moving the gathered hem.
            if 2.3 < y < 4.0:
                z += .045 * max(0, min(1, (.60 - t) / .28))
            if 4.2 < y < 6.0:
                z += .024 * max(0, min(1, (t - .75) / .12))
            # Keep the selvedge on the centre line. Let the other folds drift
            # a little between the bunched hem and the rail.
            x = t * WIDTH + sin(pi*t) * (.032 * sin(y * 1.15 + 4*t) + .008 * cos(phase) * drop)
            column.append((x, y, z))
        p.add(column, [], VELVET)
        if not i:
            continue
        n = len(column)
        for r in range(n - 1):
            ink = VELVET
            if r == 0:
                ink = BULLION if i % 2 else LINING
            elif r in (1, 3, 15, 17) or i == cols:
                ink = BULLION
            elif r in (11, 13) and i > cols - 12:
                ink = LIGHT
            elif r == 12 and i > cols - 12:
                ink = BULLION if i in (cols-11, cols-3, cols-4) else LINING
            elif r in (2, 16) or i == cols - 1:
                ink = LINING
            j = (i-1) * n + r
            p.faces.append((j, j+n, j+n+1, j+1))
            p.inks.append(ink)
    return p


def holdback():
    """A brass arm from the post round the front of the gathered velvet."""
    p = Part("Holdback")
    y = 1.94
    p.tube([(-.035, y, .10), (-.035, y, .26), (-.020, y, .315), (.03, y - .004, .345), (.16, y - .012, .352),
            (.29, y - .02, .338), (.345, y - .024, .305)], [.015, .015, .016, .017, .017, .015, .011], BRASS, 10)
    p.ball((.35, y - .024, .30), .024, LIGHT, 12, 6)
    with p.at(.15, y - .012, .362):
        p.lathe([(0, -.014), (.067, -.014), (.075, .004), (.066, .013), (.058, .011),
                 (.032, .011), (.026, .021), (.021, .020), (0, .031)], BRASS, 20,
                bands={1: SHADOW, 2: LIGHT, 4: FIELD, 6: LIGHT, 7: GARNET})
        for k in range(16):
            with p.at(turn=tau * k / 16):
                flat(p, [(-.006, .035), (.006, .035), (0, .056)], .013, LIGHT)
        # A silk drop under the rosette. The cord bows clear of the sill
        # because the shader pushes the velvet forward below the holdback.
        p.tube([(0, -.058, 0), (.006, -.108, .012), (.014, -.158, .073),
                (.015, -.193, .105)], .009, BULLION, 7, up=(1, 0, 0))
        with p.at(.015, -.182, .105, pitch=-pi/2):
            p.lathe([(0, -.180), (.053, -.180), (.052, -.164), (.022, -.094),
                     (.026, -.076), (.028, -.062), (.019, -.056),
                     (.033, -.037), (.030, -.014), (.016, 0), (0, 0)], BRASS, 12,
                    bands={0: SHADOW, 1: LIGHT, 2: BULLION, 4: FIELD, 6: LIGHT, 7: GARNET})
            for k in range(12):
                with p.at(turn=tau * k / 12):
                    p.add([(-.006, -.0525, -.164), (.006, -.0525, -.164),
                           (.003, -.0225, -.094), (-.003, -.0225, -.094)], [(0, 1, 2, 3)], SHADOW)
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
    # Stepped casting around a recessed enamel field. The lettering plane is
    # at .026, so keep the inlay below it and outside the .58 m text measure.
    outline = rounded(w, h, .038, 4)
    p.extrude(outline, -.105, .016, SHADOW)
    moulding(p, outline, [(0, .015), (.006, .022), (.014, .024), (.022, .018), (.029, .022)],
             [BRASS, LIGHT, SHADOW, BRASS])
    p.plate(0, 0, w - .058, h - .058, .016, .022, .009, FIELD)
    border = [(.307, -.324), (.307, .324), (.256, .375), (-.256, .375),
              (-.307, .324), (-.307, -.324), (-.256, -.375), (.256, -.375)]
    moulding(p, border, [(0, .023), (.004, .023)], BRASS)
    for s in (-1, 1):
        for v in (-1, 1):
            p.bolt(s * (w / 2 - .046), v * (h / 2 - .046), .022, .0085, LIGHT, Ink("5b4020", MATTE), .6 * s * v)
    # The sun through the clerestory, over two reflections on the lake.
    with p.at(y=.135):
        for k in range(9):
            with p.at(turn=(k - 4)*.34):
                flat(p, [(-.004, .029), (.004, .029), (0, .054 if k % 2 == 0 else .043)], .024, LIGHT)
        flat(p, [(.022*cos(pi*i/12), .022*sin(pi*i/12)) for i in range(13)], .024, BRASS)
        for y, half in ((-.005, .235), (-.017, .099), (-.029, .046)):
            flat(p, [(-half, y), (0, y-.005), (half, y), (0, y+.005)], .024, LIGHT)
    for s in (-1, 1):
        for x, y, r in ((s*.253, .130, .011), (s*.035, -.330, .008), (s*.055, -.330, .006)):
            flat(p, [(x+r, y), (x, y+r), (x-r, y), (x, y-r)], .024, BRASS)
    flat(p, [(.018, -.330), (0, -.306), (-.018, -.330), (0, -.354)], .024, LIGHT)
    return p


if __name__ == "__main__":
    fresh()
    for part in (panel(), holdback(), mirrored(holdback(), "HoldbackRight"), plate()):
        part.build(angle=60 if part.name == "Curtain" else 34)
    export("ballroom_morning")
