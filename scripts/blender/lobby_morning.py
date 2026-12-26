"""The Hotel Lobby on the morning after the party. Blender 5.3 -b --factory-startup -noaudio
--python-exit-code 1 -P scripts/blender/lobby_morning.py

Built with the hotel's own kit (polish_hotel.py): Godot metres, Y up, COLOR is
the tint and UV.x the finish. UV.y names the lamp circuit of a glowing part, so
game/campaign/lobby_fittings.gdshader can bring the room up in steps.
Wall pieces have their origin on the plaster and face +Z.
"""
from math import cos, pi, radians, sin, tau
from pathlib import Path
import random
import sys

import bpy
from mathutils import Vector as V

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import polish_hotel as hotel
from polish_hotel import (CRYSTAL, ENAMEL, FLAME, GILT, GILT_DARK, GILT_LIGHT, GLOW, Ink, MATTE, METAL, OPALINE,
                          Part, UP, bead, circle, clipped, cushion, flat, fresh, gem, inset, moulding, rib, rounded)

WALNUT, WALNUT_DARK = Ink("74452f", ENAMEL), Ink("412519", MATTE)
TEAL, TEAL_DEEP = Ink("245b5d", ENAMEL), Ink("12353a", ENAMEL)
IVORY, INK = Ink("f1dfbd", ENAMEL), Ink("20323a", MATTE)
CORAL, WINE = Ink("cf5746", ENAMEL), Ink("6d2430", MATTE)
RUBBER = Ink("1b1d20", MATTE)


def brick(p, x, y, z, w, h, d, ink, bevel=.01, r=.012):
    with p.at(x, y, z):
        p.extrude(rounded(w, h, r, 3), -d / 2, d / 2, ink, min(bevel, d * .4), 2, back=True)


def glyphs(text, size, bold=.0):
    """Flat outlines of Blender's own font, centred: (vertices, faces)."""
    curve = bpy.data.curves.new("glyph", type="FONT")
    curve.body, curve.size, curve.offset = text, size, bold
    curve.align_x = curve.align_y = "CENTER"
    curve.resolution_u = 3
    obj = bpy.data.objects.new("glyph", curve)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    vs, fs = [tuple(v.co) for v in mesh.vertices], [tuple(f.vertices) for f in mesh.polygons]
    bpy.data.objects.remove(obj)
    xs, ys = [v[0] for v in vs], [v[1] for v in vs]
    mx, my = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    return [(x - mx, y - my, 0) for x, y, _ in vs], fs


def letter(p, text, size, z, ink, bold=.0, back=False):
    vs, fs = glyphs(text, size, bold)
    if back:
        p.add([(-x, y, -z) for x, y, _ in vs], fs, ink)
    else:
        p.add([(x, y, z) for x, y, _ in vs], fs, ink)


# --------------------------------------------------------------- party bunting
def card(p, c, field, rim):
    """A stiff paper card on the ribbon. Read from both sides."""
    path = clipped(.50, .60, .085)
    p.extrude(path, -.007, .007, rim, .003, 1, back=True)
    for z, order in ((.0085, 1), (-.0085, -1)):
        ring = inset(path, .030)[::order]
        flat(p, ring, z, field)
    ink = INK if field is IVORY else IVORY
    letter(p, c, .47, .0105, ink, .012)
    letter(p, c, .47, .0105, ink, .012, back=True)


def bunting():
    """PARTY OF THE CENTURY, strung from wall to wall. The end has torn loose."""
    text, pitch = "PARTY OF THE CENTURY", .605
    places, x = [], -7.40
    for ch in text:
        places.append((ch, x))
        x += pitch if ch != " " else .30
    fields = (IVORY, CORAL, TEAL)
    height = lambda q: 3.86 + .0148 * (q + 1.6) ** 2
    p = Part("Bunting")
    left = [(ch, x) for ch, x in places[:-3]]
    ends = (-8.78, left[-1][1] + .33)
    p.tube([(q, height(q) + .335, 0) for q in [ends[0] + (ends[1] - ends[0]) * i / 40 for i in range(41)]], .012, GILT, 5)
    n = 0
    for ch, x in left:
        if ch == " ":
            with p.at(x - .15, height(x) + .16):
                hotel.gem(p, 0, 0, .05, -.01, .02, OPALINE)
            continue
        slope = .0296 * (x + 1.6)
        with p.at(x, height(x), turn=slope + (.05 if n % 3 == 1 else -.03 if n % 4 == 2 else 0), pitch=.05 * sin(n * 2.1)):
            card(p, ch, fields[n % 3], GILT)
        n += 1
    p.build()
    # The torn end: three cards on a loose ribbon, origin at the tear.
    p = Part("Torn")
    path = [(0, 0, 0)]
    for i in range(1, 13):
        t = i / 12
        path.append((.20 * sin(t * 2.3), -1.66 * t, .05 * sin(t * 5)))
    p.tube(path, .012, GILT, 5)
    for k, (ch, _) in enumerate(places[-3:]):
        t = .19 + k * .335
        with p.at(.20 * sin(t * 2.3), -1.66 * t - .05, .02, turn=(.30, -.22, .44)[k], yaw=(.25, -.35, .5)[k]):
            card(p, ch, fields[(n + k) % 3], GILT)
    p.build()
    # The far wall still holds its own scrap of ribbon.
    p = Part("Stub")
    p.tube([(0, 0, 0), (-.10, -.16, .01), (-.13, -.42, .03), (-.09, -.66, .02), (-.17, -.88, .05)], .012, GILT, 5)
    p.dome(0, 0, 0, .05, .04, GILT_LIGHT, 12, 3)
    p.build()


def streamers():
    """One paper chain swag of unit length, and one curl that hangs down."""
    for name, inks in (("Curl", (CORAL, IVORY)), ("CurlTeal", (TEAL, Ink("e8b34f", ENAMEL)))):
        p = Part(name)
        n, turns, drop = 84, 6.2, 1.15
        rows = []
        for i in range(n + 1):
            t = i / n
            a = t * tau * turns
            r = .035 + .055 * sin(pi * min(1, t * 1.6)) * (1 - .35 * t)
            c = V((r * cos(a) + .05 * sin(t * 3), -drop * t, r * sin(a)))
            rows += [tuple(c + V((0, .021, 0))), tuple(c - V((0, .021, 0)))]
        quads = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n)]
        p.add(rows, quads, inks[0])
        p.add(rows, [f[::-1] for f in quads], inks[1])
        p.build()
    p = Part("Balloon")
    with p.at(pitch=UP):
        prof = [(0, -.205), (.018, -.20), (.045, -.175), (.105, -.10), (.150, -.01), (.163, .07), (.150, .145), (.105, .20), (.05, .225), (0, .232)]
        p.lathe(prof, Ink("ffffff", ENAMEL, 1), 32)
        p.lathe([(.022, -.225), (.028, -.212), (.010, -.200)], Ink("ffffff", ENAMEL, 1), 8)
    p.tube([(0, -.215, 0), (.02, -.36, .01), (-.02, -.52, -.01), (.03, -.70, .02), (0, -.86, 0)], .0035, IVORY, 4)
    p.build()


# --------------------------------------------------------------- right-hand wall
def picture_light(p, y, half, circuit=1):
    """Brass gallery lamp on two swan necks. Its tube is on the wall circuit."""
    for s in (-1, 1):
        x = s * half * .55
        p.dome(x, y, .0, .055, .03, GILT, 14, 3)
        p.tube([(x, y, .02), (x, y + .03, .10), (x, y + .09, .17), (x, y + .08, .245)], .012, GILT, 7, up=(1, 0, 0))
    n, r = 10, .058
    arc = [(r * cos(-.2 + (pi + .4) * i / n), r * sin(-.2 + (pi + .4) * i / n)) for i in range(n + 1)]
    with p.at(-half, y + .035, .255, yaw=pi / 2):
        p.extrude(arc + [(a * .88, b * .88) for a, b in reversed(arc)], 0, half * 2, GILT)
        for x in (0, half * 2):
            p.extrude(arc, x - .006, x + .006, GILT_LIGHT)
    p.tube([(-half + .03, y + .028, .255), (half - .03, y + .028, .255)], .030, Ink("ffe9bd", GLOW, circuit), 10)


def mirror():
    """Stepped deco mirror, 1.62 x 2.72 m, its silver a separate part."""
    p = Part("MirrorFrame")
    w, h, c = 1.62, 2.72, .34
    outline = clipped(w, h, c)
    moulding(p, outline, [(0, .0), (0, .045), (.012, .060), (.030, .064), (.044, .052), (.050, .040), (.066, .040),
                          (.074, .052), (.092, .056), (.106, .044), (.112, .024)],
             [GILT_DARK, GILT, GILT_LIGHT, GILT, GILT_DARK, TEAL_DEEP, GILT, GILT_LIGHT, GILT, GILT_DARK])
    # Three stepped fins on the crown and one keystone jewel below.
    for i, (x, top) in enumerate(((0, .30), (-.13, .22), (.13, .22), (-.26, .14), (.26, .14))):
        bead(p, (x, h / 2 - .04), (x, h / 2 + top), .085, .0, .055 - .008 * abs(i // 2), GILT_LIGHT if i == 0 else GILT)
    gem(p, 0, h / 2 - .02, .050, .040, .085, Ink("8ff0dc", GLOW, 1), GILT_LIGHT)
    p.plate(0, -h / 2 - .02, .62, .10, 0, .055, .03, GILT, .014)
    for x in (-.17, 0, .17):
        p.dome(x, -h / 2 - .02, .052, .022, .018, GILT_LIGHT, 12, 3)
    # Bevelled border strips, laid on the glass.
    p.build()
    g = Part("MirrorGlass")
    path = inset(outline, .104)
    flat(g, path, .026, Ink("dfe8e6", ENAMEL))
    moulding(g, path, [(0, .024), (.028, .0285)], Ink("dfe8e6", ENAMEL))
    g.build()


def cabinet_keys():
    """Room keys behind the night porter's chair: four floors of brass hooks."""
    p = Part("KeyCabinet")
    w, h, cy = 3.02, 1.98, 0
    p.extrude(rounded(w, h, .05, 4), 0, .050, WALNUT_DARK, .010, 2)
    moulding(p, rounded(w, h, .05, 4), [(0, .0), (0, .105), (.014, .122), (.050, .126), (.072, .112), (.078, .060)],
             [WALNUT, WALNUT, WALNUT, WALNUT, GILT])
    flat(p, rounded(w - .15, h - .15, .02, 3), .056, TEAL)
    # Cornice with the title plate, a stepped sunburst at either side.
    p.plate(0, h / 2 + .045, w + .16, .10, 0, .165, .02, WALNUT, .018)
    p.plate(0, h / 2 + .006, w + .06, .020, 0, .150, .006, GILT, .004)
    with p.at(0, h / 2 - .225):
        p.extrude(clipped(1.36, .235, .055), .050, .082, GILT, .010, 2)
        p.extrude(clipped(1.29, .178, .040), .080, .088, TEAL_DEEP, .003, 1)
        letter(p, "ROOM KEYS", .150, .0895, GILT_LIGHT, .003)
    rng = random.Random(101)
    for s in (-1, 1):
        for i in range(5):
            a = pi / 2 + s * (.25 + i * .27)
            o = V((s * .75, h / 2 - .33))
            bead(p, tuple(o + V((cos(a), sin(a))) * .05), tuple(o + V((cos(a), sin(a))) * (.23 - .012 * i)), .017, .056, .068, GILT)
    cols, rows = 9, 4
    for row in range(rows):
        y = .470 - row * .360
        rib(p, [(-w / 2 + .10, y + .075), (w / 2 - .10, y + .075)], cushion(.030, .056, .082), GILT)
        for col in range(cols):
            x = (col - 4) * .315
            number = (row + 1) * 100 + col + 1
            special = number == 101
            with p.at(x, y):
                p.lathe([(.022, .056), (.022, .064), (.011, .070), (.011, .115), (.020, .120), (.020, .128), (0, .132)], GILT_LIGHT, 10)
                p.plate(0, -.238, .150, .056, .056, .064, .008, GILT if not special else GILT_LIGHT, .003)
                with p.at(0, -.238):
                    letter(p, str(number), .050, .0645, INK, .002)
            # Guest 101 and a few late sleepers still have theirs.
            if special or (row * 5 + col * 3) % 11 == 4:
                continue
            tilt = rng.uniform(-.10, .10)
            with p.at(x, y, .105, turn=tilt):
                p.ring(.026, .0042, 0, GILT_LIGHT, 14, 5, pi / 2)
                with p.at(-.001, -.095, -.006):
                    path = [(0, .076), (.036, .040), (.036, -.052), (.018, -.076), (-.018, -.076), (-.036, -.052), (-.036, .040)]
                    fob = (CORAL, IVORY, TEAL_DEEP, WINE)[(row + col) % 4]
                    p.extrude(path[::-1], 0, .012, fob, .003, 1)
                    moulding(p, path[::-1], [(0, .006), (0, .0145), (.006, .0145), (.007, .011)], GILT)
    # Ring of light around the empty hook of Room 101.
    with p.at(-4 * .315, .470):
        p.lathe([(.075, .057), (.075, .066), (.062, .066), (.062, .057)], Ink("9ff7e6", GLOW, 4), 28)
    picture_light(p, h / 2 + .14, .95)
    p.build()


def clocks():
    p = Part("Clock")
    r = .435
    p.lathe([(r + .055, 0), (r + .055, .045), (r + .040, .070), (r + .012, .078), (r - .012, .068), (r - .022, .050), (r - .030, .046)], GILT, 48,
            bands={2: GILT_LIGHT, 5: GILT_DARK})
    p.lathe([(r - .026, .046), (0, .047)], Ink("fbefcf", GLOW, 1), 48)
    p.lathe([(.315, .0478), (.300, .0478)], INK, 40)
    for i in range(12):
        a = tau * i / 12
        big = i % 3 == 0
        c, s = cos(a), sin(a)
        l0, l1, wide = (.325, .392, .030) if big else (.345, .390, .013)
        q = V((-s, c)) * wide / 2
        flat(p, [(c * l0 - q.x * .5, s * l0 - q.y * .5), (c * l1 - q.x, s * l1 - q.y), (c * l1 + q.x, s * l1 + q.y), (c * l0 + q.x * .5, s * l0 + q.y * .5)], .049, INK)
    # Rays between the case and its plaque.
    for i in range(7):
        a = -pi / 2 + (i - 3) * .17
        bead(p, (cos(a) * (r + .07), sin(a) * (r + .07)), (cos(a) * (r + .155 - .012 * abs(i - 3)), sin(a) * (r + .155 - .012 * abs(i - 3))), .022, 0, .030, GILT)
    p.extrude([(x, y - r - .245) for x, y in clipped(.86, .175, .045)], 0, .034, GILT, .008, 2)
    p.extrude([(x, y - r - .245) for x, y in clipped(.80, .125, .032)], .033, .040, TEAL_DEEP, .003, 1)
    p.build()
    for name, length, wide in (("HourHand", .205, .034), ("MinuteHand", .315, .024)):
        p = Part(name)
        p.extrude([(-wide * .35, -.05), (wide * .35, -.05), (wide * .5, length * .62), (0, length), (-wide * .5, length * .62)], 0, .006, INK, .002, 1)
        p.lathe([(.024, 0), (.024, .010), (.012, .014), (0, .014)], GILT, 14)
        p.build()


def directory():
    """House directory for the south wall. The game letters it."""
    p = Part("Directory")
    w, h = 1.72, 2.36
    p.extrude(clipped(w, h, .16), 0, .040, WALNUT_DARK, .008, 1)
    moulding(p, clipped(w, h, .16), [(0, 0), (0, .070), (.016, .086), (.040, .088), (.056, .072), (.060, .044)], [GILT_DARK, GILT, GILT_LIGHT, GILT, GILT_DARK])
    flat(p, clipped(w - .12, h - .12, .12), .044, TEAL_DEEP)
    for i in range(9):
        a = pi / 2 + (i - 4) * .23
        bead(p, (cos(a) * .10, h / 2 - .06 + sin(a) * .06), (cos(a) * (.34 - .02 * abs(i - 4)), h / 2 - .06 + sin(a) * (.34 - .02 * abs(i - 4))), .030, .0, .062, GILT if i % 2 else GILT_LIGHT)
    rib(p, [(-w / 2 + .16, h / 2 - .43), (w / 2 - .16, h / 2 - .43)], cushion(.016, .044, .054), GILT)
    picture_light(p, h / 2 + .34, .46)
    p.build()


# --------------------------------------------------------------- floor pieces
def case(p, x, y, z, w, h, d, skin, strap, turn=0.0, tag=False):
    """Leather suitcase lying on its back or standing: rounded shell, straps, locks."""
    with p.at(x, y, z, yaw=turn):
        with p.at(0, 0, 0):
            p.extrude(rounded(w, h, .045, 4), -d / 2, d / 2, skin, .016, 2, back=True)
            for sx in (-1, 1):
                brick(p, sx * w * .30, 0, 0, .040, h + .012, d + .012, strap, .004, .004)
                brick(p, sx * w * .30, 0, d / 2 + .010, .052, .046, .012, GILT, .003)
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        p.ball((sx * (w / 2 - .032), sy * (h / 2 - .032), sz * (d / 2 - .022)), .034, GILT_DARK, 8, 6)
            p.tube([(-.075, h / 2, 0), (-.070, h / 2 + .036, 0), (0, h / 2 + .046, 0), (.070, h / 2 + .036, 0), (.075, h / 2, 0)], .012, strap, 7)
            p.plate(0, h * .12, .10, .07, d / 2, d / 2 + .006, .01, GILT, .002)


def cart():
    """Birdcage bell cart, 1.16 x 0.64 m on its castors, 1.86 m tall."""
    p = Part("BellCart")
    w, d, deck = 1.08, .56, .235
    brick(p, 0, deck - .035, 0, w + .06, .070, d + .06, GILT, .016, .03)
    brick(p, 0, deck + .008, 0, w - .02, .022, d - .02, WINE, .006, .01)
    # Rubber bumper all round.
    ring = [(x, deck - .035, z) for x, z in rounded(w + .085, d + .085, .06, 5)]
    p.tube(ring, .017, RUBBER, 8, closed=True, up=(0, 1, 0))
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * (w / 2 - .10), sz * (d / 2 - .08)
            brick(p, x, .140, z, .052, .070, .060, GILT_DARK, .008)
            with p.at(x + .018, .078, z, yaw=pi / 2):
                p.lathe([(.040, -.020), (.070, -.020), (.078, -.012), (.078, .012), (.070, .020), (.040, .020)], RUBBER, 18)
                p.lathe([(.046, -.022), (.046, .022), (.016, .030), (0, .030)], GILT, 14)
    # Two hoops crossing over the deck, tied at the crown.
    for sz in (-1, 1):
        z = sz * (d / 2 - .035)
        path = [(-w / 2 + .05, deck, z)]
        path += [(-w / 2 + .05, 1.20, z)]
        for i in range(1, 16):
            a = pi - pi * i / 16
            path.append(((w / 2 - .05) * cos(a), 1.20 + .50 * sin(a), z * (1 - .72 * sin(a))))
        path += [(w / 2 - .05, 1.20, z), (w / 2 - .05, deck, z)]
        p.tube(path, .018, GILT_LIGHT, 10)
        for sx in (-1, 1):
            with p.at(sx * (w / 2 - .05), deck, z, pitch=UP):
                p.lathe([(.042, 0), (.042, .014), (.030, .024), (.024, .050), (.019, .056)], GILT, 14)
            p.ball((sx * (w / 2 - .05), 1.20, z), .030, GILT_LIGHT, 12, 8)
    p.tube([(-w / 2 + .06, 1.30, 0), (w / 2 - .06, 1.30, 0)], .014, GILT, 8)
    for sx in (-1, 1):
        p.tube([(sx * (w / 2 - .055), 1.30, -d / 2 + .05), (sx * (w / 2 - .055), 1.30, d / 2 - .05)], .013, GILT, 8)
    with p.at(0, 1.700, 0, pitch=UP):
        p.lathe([(.05, -.03), (.075, -.01), (.075, .01), (.04, .03), (.022, .05), (.040, .085), (.034, .115), (0, .135)], GILT_LIGHT, 18)
    # Guest 101's luggage, packed in a hurry.
    case(p, -.06, deck + .125, .02, .80, .21, .46, Ink("8d5233", ENAMEL), Ink("5a2f1c", MATTE))
    case(p, .05, deck + .325, -.01, .64, .17, .40, Ink("2d6062", ENAMEL), Ink("d9b98c", MATTE), .10)
    with p.at(-.20, deck + .415, .0, pitch=UP):
        p.lathe([(.0, 0), (.155, 0), (.158, .12), (.170, .12), (.172, .165), (.160, .178), (0, .184)], Ink("e9d7b4", ENAMEL), 26,
                bands={1: Ink("e9d7b4", ENAMEL), 2: CORAL, 3: CORAL})
    # A party hat left on top and a tie over the rail.
    with p.at(.20, deck + .415, .05, pitch=UP):
        p.lathe([(.088, 0), (.0, .235)], Ink("e8b34f", ENAMEL), 18)
        p.ball((0, 0, .24), .026, CORAL, 10, 6)
    vs = [(.27, 1.316, .015), (.33, 1.316, .015), (.342, .90, .030), (.300, .845, .030), (.258, .90, .030)]
    p.add(vs, [(0, 4, 3, 2, 1)], CORAL)
    p.add(vs, [(0, 1, 2, 3, 4)], CORAL)
    p.build()
    # The cart's own little bell swings on its own pivot.
    p = Part("CartBell")
    with p.at(pitch=UP):
        p.lathe([(.0, -.022), (.012, -.022), (.030, -.045), (.040, -.085), (.058, -.108), (.050, -.108), (.032, -.082), (0, -.05)], GILT_LIGHT, 20)
        p.ball((0, 0, -.108), .013, GILT_DARK, 8, 6)
        p.ring(.016, .004, -.010, GILT, 12, 5)
    p.build()


def tag():
    """Brass room tag with a coral tassel, flat on the floor facing up at yaw 0."""
    p = Part("Tag101")
    path = clipped(.210, .300, .062)
    p.extrude(path, 0, .014, GILT_LIGHT, .004, 2, back=True)
    moulding(p, inset(path, .010), [(0, .014), (.004, .019), (.012, .019), (.016, .0145)], GILT)
    letter(p, "101", .098, .0155, INK, .003)
    with p.at(0, .112, .0):
        p.lathe([(.022, .014), (.022, .021), (.013, .021), (.013, .010)], GILT, 16)
        p.ring(.040, .006, .018, GILT, 20, 6)
    for i in range(7):
        a = pi / 2 + (i - 3) * .13
        p.tube([(0, .155, .012), (cos(a) * .06, .155 + sin(a) * .06, .020), (cos(a) * .135, .150 + sin(a) * .135, .008)], .0085, CORAL, 5)
    p.ball((0, .162, .014), .017, GILT, 10, 6)
    p.build()


def weight():
    """What holds a bunch of balloons down: a foil parcel, pinched under a bow."""
    p = Part("BalloonWeight")
    foil, bow = Ink("ffffff", ENAMEL), Ink("ffffff", MATTE)
    with p.at(pitch=-pi / 2):
     p.lathe([(0, 0), (.066, 0), (.080, .012), (.084, .040), (.074, .072), (.046, .092), (.020, .102),
             (.016, .110), (.030, .124), (.044, .142), (.030, .134), (.010, .118), (0, .118)], foil, 14)
    p.build()


def runner():
    """Wool runner from the station to the lift doors. Lies under the paper."""
    p = Part("Runner")
    x, z0, z1 = 1.28, -8.55, 5.35
    wine, deep, sand, teal = Ink("7c2f38", MATTE), Ink("55202b", MATTE), Ink("d8a864", MATTE), Ink("28585a", MATTE)

    def band(a, b, ink, y=.004):
        """A frame between two insets of the same rectangle."""
        q = lambda i: [(-x + i, y, z0 + i), (-x + i, y, z1 - i), (x - i, y, z1 - i), (x - i, y, z0 + i)]
        vs = q(a) + q(b)
        p.add(vs, [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)], ink)
    band(0, .07, deep)
    band(.07, .10, sand)
    band(.10, .24, teal)
    band(.24, .265, sand)
    a = .265
    p.add([(-x + a, .004, z0 + a), (-x + a, .004, z1 - a), (x - a, .004, z1 - a), (x - a, .004, z0 + a)], [(0, 1, 2, 3)], wine)
    # Woven fans down the middle, each a hand above the last, 0.7 mm proud.
    count = 13
    step = (z1 - z0 - .9) / count
    for i in range(count):
        cz = z1 - .52 - step * i
        for k, (r0, r1, ink) in enumerate(((.60, .565, sand), (.50, .43, deep), (.36, .335, sand), (.22, .0, teal))):
            n = 16
            arc = [(-cos(pi * j / n), sin(pi * j / n)) for j in range(n + 1)]
            vs = [(c * r0 * 1.32, .0047, cz - s * r0) for c, s in arc] + [(c * r1 * 1.32, .0047, cz - s * r1) for c, s in arc]
            p.add(vs, [(j, j + n + 1, j + n + 2, j + 1) for j in range(n)], ink)
        for s in (-1, 1):
            q = .055
            p.add([(s * .90, .0047, cz - .30 + q * 1.7), (s * .90 + q, .0047, cz - .30), (s * .90, .0047, cz - .30 - q * 1.7), (s * .90 - q, .0047, cz - .30)], [(0, 1, 2, 3)], sand)
    # A short fringe at both ends.
    for z, s in ((z0, -1), (z1, 1)):
        for i in range(52):
            fx = -x + .025 + i * (2 * x - .05) / 51
            vs = [(fx - .011, .004, z), (fx + .011, .004, z), (fx + .007 + .004 * (i % 3), .004, z + s * .075), (fx - .007 + .004 * (i % 3), .004, z + s * .075)]
            p.add(vs, [(0, 3, 2, 1)] if s > 0 else [(0, 1, 2, 3)], sand)
    for i, f in enumerate(p.faces):
        n = (p.verts[f[1]] - p.verts[f[0]]).cross(p.verts[f[2]] - p.verts[f[1]])
        if n.y < 0:
            p.faces[i] = f[::-1]
    p.build(smooth=False)


def main():
    fresh()
    hotel.chandelier("LobbyChandelier", -.035, .0, ((1.02, -.96), (.60, -1.34)), -1.80, 8, 34, .64, .30, -.44)
    bunting()
    streamers()
    mirror()
    cabinet_keys()
    clocks()
    directory()
    cart()
    tag()
    weight()
    runner()
    hotel.export("lobby_morning")


if __name__ == "__main__":
    main()
