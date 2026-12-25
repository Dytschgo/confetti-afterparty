"""Tidal hall polish kit: opal globe lamps, the Pearl Current showcase and
the gallery bridge over the north door.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -noaudio \
    --python-exit-code 1 -P scripts/blender/polish_tidal.py [-- tidal_globe_lamp ...]

Same conventions as hero_tidal_reef.py: Godot metres, +Y up, one Kit per node.
"""
from math import cos, sin, pi, tau
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from mathutils.geometry import tessellate_polygon
from hero_tidal_reef import Kit, V, UP, X, Z, bez, taper, finish, reset, export


def face_out(k, start, centre):
    """Turn an open shell (faces from start on) so it faces away from centre."""
    total = 0.0
    for f in k.f[start:]:
        a, b, c = (k.v[i] for i in f[:3])
        total += (b - a).cross(c - a).dot((a + b + c) / 3 - V(centre))
    if total < 0:
        k.f[start:] = [tuple(reversed(f)) for f in k.f[start:]]


# ------------------------------------------------------------- globe lamps
# Origin: the globe's centre. The globe has radius 1 (1.14 high), so an
# instance scale is the lamp size in metres. GlobeUpright stands on
# y = -1.58. GlobeBracket meets its wall or pier at z = -1.4, facing +Z.

def tidal_globe_lamp():
    reset()
    objs = []
    for low in (False, True):
        for bracket in (False, True):
            k = Kit()
            brass = k.mat(finish("LampBrass", "e2a24e", 0.9, 0.26))
            opal = k.mat(finish("LampOpal", "ffe9c8", 0.0, 0.22, 1.05))
            seg, rows = (14, 8) if low else (28, 14)
            k.ellipsoid(V(), (1, 1.14, 1), opal, seg, rows)
            # Scalloped cup: closed wall with eight petals that hug the globe.
            petals = 16 if low else 24
            rings = []
            outer = [(0.20, -1.22), (0.52, -1.13), (0.83, -0.86), (1.05, -0.50)]
            inner = [(0.97, -0.50), (0.76, -0.80), (0.40, -1.02)]
            for i, (r, y) in enumerate(outer + inner):
                lip = max(0.0, (y + 0.86) / 0.36)
                ring = []
                for j in range(petals):
                    a = tau * j / petals
                    wave = abs(cos(4 * a))
                    ring.append(V((r * cos(a), y + lip * 0.20 * (wave - 0.35), r * sin(a)))
                                * (1 + 0.035 * wave * (i > 0)))
                rings.append(ring)
            k.rings(rings, brass, loop=True)
            # Finial on the crown.
            k.lathe(V(), [(0.0, 1.10), (0.30, 1.08), (0.33, 1.13), (0.16, 1.19), (0.10, 1.27),
                          (0.15, 1.34), (0.09, 1.43), (0.0, 1.50)], brass, 6 if low else 10)
            if not bracket:
                k.lathe(V(), [(0.0, -1.58), (0.70, -1.58), (0.72, -1.50), (0.50, -1.43), (0.24, -1.36),
                              (0.24, -1.26), (0.36, -1.18), (0.0, -1.10)], brass, 8 if low else 14)
            else:
                # Drop finial, swan-neck arm and a stepped wall rosette.
                k.lathe(V(), [(0.0, -1.72), (0.09, -1.64), (0.14, -1.54), (0.07, -1.45), (0.17, -1.36),
                              (0.34, -1.27), (0.36, -1.18), (0.0, -1.10)], brass, 6 if low else 10)
                k.tube(bez((0, -1.33, 0), (0, -1.40, -0.62), (0, -1.02, -0.92), (0, -0.62, -1.36), 5 if low else 9),
                       0.10, brass, 6 if low else 8)
                k.lathe(V((0, -0.62, -1.4)), [(0.0, 0.24), (0.14, 0.20), (0.18, 0.10), (0.36, 0.06), (0.40, -0.02),
                                              (0.40, -0.35), (0.0, -0.35)], brass, 8 if low else 14, axis=Z)
            objs.append(k.build(("GlobeBracket" if bracket else "GlobeUpright") + ("Low" if low else "")))
    export(objs, "tidal_globe_lamp.glb", (-1.15, -1.75, -1.76), (1.15, 1.51, 1.15), 5200)


# -------------------------------------------------- Pearl Current showcase
# Origin: stage_pearl.gd's local origin. The clear tank volume is
# |x| 4.2, y 1.0..6.2, |z| 0.9 (pearl_current.gd LEFT..CEILING, DEPTH).
# Only the footprint of the old box (|x| 4.85, |z| 1.35) is used below it.
# Nodes: PearlShowcase; GaugeNeedle, whose origin is the gauge pivot.

GAUGE = V((4.0, 0.41, 1.32))


def tidal_pearl_showcase():
    reset()
    k = Kit()
    ink = k.mat(finish("CabinetInk", "0d2236", 0.3, 0.3))
    teal = k.mat(finish("CabinetTeal", "0f5a6e", 0.35, 0.28, 0.12))
    brass = k.mat(finish("CabinetBrass", "f0b048", 0.88, 0.24))
    gilt = k.mat(finish("CabinetGilt", "ffe2a0", 0.92, 0.18))
    pearl = k.mat(finish("ShowcasePearl", "fff1d6", 0.0, 0.3, 1.5))
    dial = k.mat(finish("GaugeDial", "fff3da", 0.0, 0.5, 0.35))
    red = k.mat(finish("GaugeRed", "e8413a", 0.0, 0.45, 0.4))

    # Plinth: rounded plan, waisted lacquer body between two mouldings.
    def plan(y, w, d, r=0.22, n=6):
        ring = []
        for q in range(4):
            sx, sz = (1, 1, -1, -1)[q], (1, -1, -1, 1)[q]
            for j in range(n + 1):
                a = pi / 2 * j / n
                ox, oz = (sin(a), cos(a)) if q % 2 == 0 else (cos(a), sin(a))
                ring.append(V((sx * (w - r + r * ox), y, sz * (d - r + r * oz))))
        return ring
    k.rings([plan(y, 4.8 - i, 1.3 - i) for y, i in
             ((-0.80, 0.0), (-0.66, 0.0), (-0.62, 0.05), (0.66, 0.05), (0.72, 0.0), (0.80, 0.0))], ink, cap0=True)
    face_out(k, 0, (0, 0, 0))
    start = len(k.f)
    # Counter: a stepped bullnose with a lacquer top around the sand tray.
    k.rings([plan(y, 4.8 + g, 1.3 + g) for y, g in
             ((0.775, -0.01), (0.775, 0.02), (0.80, 0.045), (0.835, 0.05), (0.865, 0.04), (0.88, 0.01),
              (0.90, 0.0), (0.90, -0.05))], brass)
    k.rings([plan(0.90, 4.75, 1.25), plan(0.90, 4.34, 1.04)], ink)
    face_out(k, start, (0, 0, 0))
    k.loop(plan(0.70, 4.80, 1.30), 0.022, gilt, 6)
    k.loop(plan(-0.60, 4.77, 1.27), 0.03, brass, 6)

    # Front: inlaid teal panels, reeded pilasters and three scallops on cups.
    front = 1.25
    for x in (-3.55, -1.18, 1.18, 3.02):
        for j in range(-1, 2):
            k.tube([V((x + 0.085 * j, -0.55, front + 0.012)), V((x + 0.085 * j, 0.62, front + 0.012))], 0.036, brass, 8)
        for y in (-0.52, 0.60):
            k.rbox((x, y, front + 0.025), (0.32, 0.085, 0.085), gilt, 0.02, seg=2)
    for x0, x1 in ((-3.35, -1.38), (-0.98, 0.98), (1.38, 2.82)):
        mid, half = (x0 + x1) / 2, (x1 - x0) / 2
        k.rbox((mid, 0.04, front), (x1 - x0, 1.10, 0.03), teal, 0.012, seg=2)
        notch = 0.13
        frame = [(-half, -.51 + notch), (-half + notch, -.51), (half - notch, -.51), (half, -.51 + notch),
                 (half, .51 - notch), (half - notch, .51), (-half + notch, .51), (-half, .51 - notch)]
        pts = [V((mid + a * 0.95, 0.04 + b, front + 0.022)) for a, b in frame]
        for i in range(8):
            k.tube([pts[i - 1], pts[i]], 0.014, gilt, 6)
    # stage_pearl.gd seats the game's own ScallopLid on each cup and the crest.
    for i, x in enumerate((-2.365, 0.0, 2.10)):
        c = V((x, 0.32, front + 0.02))
        k.lathe(c, [(0.0, 0.0), (0.335, 0.0), (0.345, 0.025), (0.31, 0.05), (0.0, 0.045)], gilt, 32, axis=Z)
        # Speed lines step outwards from each cup.
        for side in (-1, 1):
            for j, reach in enumerate((0.42, 0.34, 0.24)):
                y = 0.33 + 0.11 * (1 - j)
                reach *= 0.60 if i == 2 else 1.0
                k.tube([V((x + side * 0.40, y, front + 0.02)), V((x + side * (0.40 + reach), y, front + 0.02))],
                       0.013, gilt, 6)
    for side in (-1, 1):
        for z in (-0.62, 0.0, 0.62):
            k.box((side * 4.75, 0.04, z), (0.03, 1.05, 0.5), teal)

    # Tank frame. Reeded corner columns stand just outside the glass.
    px, pz = 4.31, 1.01
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = V((sx * px, 0.90, sz * pz))
            k.lathe(c, [(0.0, 0.0), (0.155, 0.0), (0.16, 0.05), (0.135, 0.08), (0.145, 0.12), (0.115, 0.17),
                        (0.082, 0.22), (0.082, 5.10), (0.115, 5.15), (0.12, 5.19), (0.10, 5.22), (0.15, 5.30),
                        (0.155, 5.52), (0.12, 5.56), (0.0, 5.57)], brass, 14)
            for j in range(8):
                d = V((cos(tau * j / 8), 0, sin(tau * j / 8)))
                k.tube([c + d * 0.082 + UP * 0.20, c + d * 0.082 + UP * 5.13], 0.022, gilt if j % 2 else brass, 5,
                       caps=False)
            for y in (1.78, 3.46):
                k.lathe(c + UP * y, [(0.10, -0.07), (0.118, -0.05), (0.125, 0.0), (0.118, 0.05), (0.10, 0.07)], ink, 14, loop=True)
                for dy in (-0.075, 0.075) if sz > 0 else ():
                    k.torus(c + UP * (y + dy), 0.108, 0.014, gilt, UP, 14, 5)
            # Pearl finial in a scalloped cup.
            k.lathe(c + UP * 5.56, [(0.0, 0.0), (0.075, 0.0), (0.05, 0.035), (0.085, 0.075), (0.125, 0.13), (0.10, 0.12),
                                    (0.0, 0.08)], gilt, 16)
            k.ellipsoid(c + UP * 5.76, (0.13, 0.13, 0.13), pearl, 16, 9)

    # Sill and cornice: one stepped section per side, tucked into the columns.
    def rail(a, b, out, mat, section):
        a, b, out = V(a), V(b), V(out)
        k.rings([[p + out * d + UP * y for d, y in section] for p in (a, b)], mat, smooth=False, cap0=True, cap1=True)
    sill = [(0.02, 0.0), (0.20, 0.0), (0.20, 0.05), (0.165, 0.075), (0.165, 0.11), (0.12, 0.155), (0.02, 0.155)]
    cornice = [(0.015, 0.0), (0.09, 0.0), (0.115, 0.03), (0.115, 0.07), (0.09, 0.09), (0.09, 0.25), (0.13, 0.28),
               (0.17, 0.33), (0.17, 0.37), (0.12, 0.40), (0.015, 0.40)]
    for out, span, off in ((Z, 4.28, 0.9), (-Z, 4.28, 0.9), (X, 0.98, 4.2), (-X, 0.98, 4.2)):
        along = X if abs(out.z) > 0 else Z
        for y, section in ((0.90, sill), (6.14, cornice)):
            rail(along * -span + out * off + UP * y, along * span + out * off + UP * y, out, brass, section)
        # Ink frieze with gilt beads on the cornice, a gilt bead on the sill.
        k.bar(along * -(span - 0.12) + out * (off + 0.095) + UP * 6.315,
              along * (span - 0.12) + out * (off + 0.095) + UP * 6.315, 0.115, 0.03, ink, up=out)
        k.tube([along * -(span - 0.1) + out * (off + 0.118) + UP * 6.19, along * (span - 0.1) + out * (off + 0.118) + UP * 6.19],
               0.017, gilt, 6)
        k.tube([along * -(span - 0.1) + out * (off + 0.165) + UP * 0.985, along * (span - 0.1) + out * (off + 0.165) + UP * 0.985],
               0.014, gilt, 6)
        if out == -Z:
            # The back cornice shows its inside through the tank.
            k.bar(along * -(span - 0.1) + out * (off + 0.012) + UP * 6.34, along * (span - 0.1) + out * (off + 0.012) + UP * 6.34,
                  0.22, 0.012, ink, up=out)
            for y in (6.205, 6.475):
                k.tube([along * -(span - 0.1) + out * (off + 0.008) + UP * y, along * (span - 0.1) + out * (off + 0.008) + UP * y],
                       0.014, gilt, 5)
        n = 27 if along == X else 5
        for i in range(n):
            t = (2 * (i + 0.5) / n - 1) * (span - 0.2)
            if out == -Z or (out == Z and abs(t) < 0.62):
                continue
            k.ellipsoid(along * t + out * (off + 0.11) + UP * 6.315, (0.026, 0.036, 0.026), gilt, 6, 4)
    # Crest: a pearl scallop over the front cornice with two shell scrolls.
    crest = V((0, 6.20, 1.045))
    k.lathe(crest + V((0, 0.10, -0.02)), [(0.0, 0.0), (0.27, 0.0), (0.285, 0.03), (0.25, 0.055), (0.0, 0.05)], gilt, 32, axis=Z)
    for side in (-1, 1):
        curl = [crest + V((side * (0.30 + 0.30 * (1 - t) ** 1.2 * cos(4.6 * t) + 0.12 * t),
                           0.11 + 0.10 * sin(4.6 * t) * (1 - 0.4 * t), 0.045)) for t in (i / 18 for i in range(19))]
        k.tube(curl, taper(0.016, 0.034, 19), gilt, 7)
    # Corner spandrels brace the front posts without entering the pane.
    for sx in (-1, 1):
        for j in range(4):
            a = pi / 2 * (j + 0.5) / 4
            root = V((sx * 4.21, 6.13, 0.985))
            k.tube([root, root + V((-sx * 0.30 * cos(a), -0.30 * sin(a), 0))], [0.013, 0.008], gilt, 5)
        k.tube([V((sx * 4.21, 6.13, 0.985)) + V((-sx * 0.31 * cos(pi / 2 * j / 10), -0.31 * sin(pi / 2 * j / 10), 0))
                for j in range(11)], 0.017, brass, 7)

    # Pressure gauge: stepped bezel, dial, ticks and a red band.
    k.lathe(GAUGE, [(0.0, -0.06), (0.345, -0.06), (0.36, -0.02), (0.355, 0.03), (0.33, 0.065), (0.30, 0.075), (0.285, 0.055),
                    (0.283, 0.02), (0.0, 0.015)], brass, 40, axis=Z)
    k.torus(GAUGE + Z * 0.055, 0.288, 0.014, gilt, Z, 40, 6)
    k.lathe(GAUGE, [(0.0, 0.016), (0.284, 0.016), (0.284, 0.022), (0.0, 0.022)], dial, 40, axis=Z)

    def on_dial(a, r, z=0.026):
        return GAUGE + V((-sin(a) * r, cos(a) * r, z))
    for i in range(13):
        a = 1.2 - 2.4 * i / 12
        major = i % 3 == 0
        k.tube([on_dial(a, 0.195 if major else 0.215), on_dial(a, 0.25)], 0.011 if major else 0.006, ink, 5)
    for i in range(6):
        a, b = -0.72 - 0.48 * i / 6, -0.72 - 0.48 * (i + 1) / 6
        k.poly([on_dial(a, 0.250), on_dial(a, 0.274), on_dial(b, 0.274), on_dial(b, 0.250)], [(3, 2, 1, 0)], red, False)
    for i in range(6):
        d = tau * (i + 0.5) / 6
        k.ellipsoid(GAUGE + V((cos(d) * 0.33, sin(d) * 0.33, 0.055)), (0.016, 0.016, 0.012), gilt, 8, 5)
    k.scallop(GAUGE + V((0, -0.19, 0.026)), UP, Z, 0.10, 0.9, 5, teal, rows=2, depth=0.006, cup=0.05)
    body = k.build("PearlShowcase")
    for p in k.v:
        # Nothing may enter the playfield, and the panes stay in front of it.
        assert not (abs(p.x) < 4.195 and 1.06 < p.y < 6.13 and abs(p.z) < 0.93), ("inside the tank", tuple(p))

    n = Kit()
    n.mat(finish("GaugeRed", "e8413a", 0.0, 0.45, 0.4))
    hub = n.mat(finish("CabinetGilt", "ffe2a0", 0.92, 0.18))
    n.slab([(-0.017, -0.075), (0.017, -0.075), (0.012, 0.16), (0.0, 0.235), (-0.012, 0.16)], (0, 0, 0.045), X, UP, 0.012, 0)
    n.lathe(V(), [(0.0, 0.03), (0.045, 0.03), (0.045, 0.055), (0.03, 0.072), (0.0, 0.078)], hub, 16, axis=Z)
    needle = n.build("GaugeNeedle")
    export([body, needle], "tidal_pearl_showcase.glb", (-4.86, -0.81, -1.36), (4.86, 6.82, 1.46), 17500)


# ---------------------------------------------------------- gallery bridge
# World metres (interior.gd _end_wall, north). Slab y 6.02..6.44, back edge
# z -10.98. The stair openings (|x| 2.70..3.95) keep their front edge at
# z -10.12: tidal_mezzanine_bridge.glb lands there. Between them the slab
# bows out over the door, and its back is cut clear of the arch crown.
FLOOR = 6.44
FRONT, BACK = -10.12, -10.98
BOW = 0.42


def _front(x, inset=0.0):
    t = min(1.0, abs(x) / 2.6)
    return FRONT + BOW * (1 - t ** 4) - inset


def _outline():
    half = [(x, _front(x)) for x in (0.0, .3, .6, .9, 1.2, 1.45, 1.7, 1.9, 2.1, 2.25, 2.4, 2.5, 2.6)]
    half += [(3.3, FRONT)]
    half += [(4.30 + 0.10 * sin(a), FRONT - 0.10 + 0.10 * cos(a)) for a in (pi / 2 * i / 5 for i in range(6))]
    half += [(4.30 + 0.10 * cos(a), BACK + 0.10 - 0.10 * sin(a)) for a in (pi / 2 * i / 5 for i in range(6))]
    half += [(1.95 - 0.09 * sin(a), BACK + 0.09 - 0.09 * cos(a)) for a in (pi / 2 * i / 3 for i in range(4))]
    half += [(1.76 + 0.10 * cos(a), -10.80 + 0.10 * sin(a)) for a in (pi / 2 * i / 3 for i in range(4))]
    left = [(-x, z) for x, z in reversed(half) if x > 0]
    return half + left


def _offset(path, d):
    """Mitred offset of the closed plan; +d grows it."""
    out = []
    n = len(path)
    for i in range(n):
        p, a, b = (V((q[0], 0, q[1])) for q in (path[i], path[i - 1], path[(i + 1) % n]))
        u, v = (p - a).normalized(), (b - p).normalized()
        n0, n1 = V((-u.z, 0, u.x)), V((-v.z, 0, v.x))
        m = (n0 + n1).normalized()
        out.append(p + m * (d / max(0.5, m.dot(n0))))
    return out


def _coral_sprig(k, root, out, size, mat, tip, rng):
    """A forked twig, thick at the root, with a pearl on each point."""
    end = root + (out + V((rng.uniform(-.5, .5), rng.uniform(-.5, .3), 0))).normalized() * size
    bend = root.lerp(end, 0.5) + V((rng.uniform(-.2, .2), rng.uniform(0, .2), 0)) * size
    k.tube([root, bend, end], [0.018, 0.014, 0.007], mat, 4, caps=False)
    side = bend + (end - root).cross(Z).normalized() * size * 0.42 * rng.choice((-1, 1)) + (end - root) * 0.25
    k.tube([bend, side], [0.012, 0.006], mat, 4, caps=False)
    for p in (end, side):
        k.ellipsoid(p, (0.017, 0.019, 0.017), tip, 5, 3)


def tidal_gallery_bridge():
    from random import Random
    rng = Random(65)
    reset()
    k = Kit()
    enamel = k.mat(finish("BridgeEnamel", "154065", 0.3, 0.32))
    brass = k.mat(finish("MezzanineBrass", "e2a24e", 0.92, 0.26))
    deck = k.mat(finish("ParquetDeck", "6d3f35", 0.1, 0.45, double=True))
    ivory = k.mat(finish("IvoryFascia", "f4e6cf", 0.1, 0.4, 0.15, double=True))
    pearl = k.mat(finish("PearlShell", "ffc2dc", 0.2, 0.25, 0.5, double=True))
    coral = k.mat(finish("GarlandCoral", "ff6b7c", 0.05, 0.45, 0.35))
    glow = k.mat(finish("PearlGlow", "fff1d6", 0.0, 0.3, 1.9))
    sea = k.mat(finish("SeaGlowStrip", "7ef4ff", 0.0, 0.3, 2.0))
    plan = _outline()

    def at(d, y):
        return [p + UP * y for p in _offset(plan, d)]

    def cap(d, y, mat, up):
        pts = at(d, y)
        faces = []
        for a, b, c in tessellate_polygon([pts]):
            n = (pts[b] - pts[a]).cross(pts[c] - pts[a])
            faces.append((a, b, c) if (n.y > 0) == up else (a, c, b))
        k.poly(pts, faces, mat, False)
    # Moulded slab: cove, fascia, bullnose.
    rows = [(-0.17, 6.055), (-0.15, 6.02), (-0.06, 6.02), (-0.02, 6.045), (0.0, 6.11), (0.0, 6.33),
            (0.03, 6.36), (0.035, 6.40), (-0.01, FLOOR)]
    k.rings([at(d, y) for d, y in rows], enamel)
    face_out(k, 0, (0, 6.23, -10.4))
    cap(-0.17, 6.055, enamel, False)
    cap(-0.01, FLOOR, enamel, True)
    k.loop(at(0.012, 6.345), 0.018, brass, 5)
    k.loop(at(0.004, 6.098), 0.016, brass, 5)
    k.loop(at(-0.16, 6.03), 0.018, brass, 5)
    # Parquet with a gilt border between the stairs.
    xs = [-2.44 + 4.88 * i / 24 for i in range(25)]
    k.sheet([[V((x, FLOOR + 0.004, _front(x, 0.24))) for x in xs], [V((x, FLOOR + 0.004, -10.62)) for x in xs]], deck)
    k.loop([V((x, FLOOR + 0.004, _front(x, 0.23))) for x in xs] + [V((x, FLOOR + 0.004, -10.63)) for x in reversed(xs)],
           0.012, brass, 5, flat=0.5)
    # Sea-light under the bow, three soffit medallions, shell frieze.
    k.tube([V((x, 6.045, _front(x, 0.25))) for x in xs], 0.02, sea, 6, flat=0.6)
    for x in (-1.45, 0.0, 1.45):
        c = V((x, 6.055, -10.30))
        k.lathe(c, [(0.0, 0.055), (0.05, 0.05), (0.075, 0.025), (0.17, 0.022), (0.19, 0.035), (0.215, 0.022), (0.22, 0.0), (0.0, 0.0)],
                brass, 28, axis=-UP)
        for j in range(8):
            a = tau * j / 8
            k.scallop(c - UP * 0.028 + 0.055 * V((cos(a), 0, sin(a))), V((cos(a), 0, sin(a))), -UP, 0.105, 0.36, 3,
                      pearl if j % 2 else ivory, rows=2, depth=0.006, cup=0.05)
        k.ellipsoid(c - UP * 0.062, (0.04, 0.03, 0.04), glow, 12, 6)
    n = 17
    for i in range(n):
        x = -2.32 + 4.64 * i / (n - 1)
        slope = (_front(x + 0.01) - _front(x - 0.01)) / 0.02
        out = V((-slope, 0, 1)).normalized()
        k.scallop(V((x, 6.115, _front(x))) + out * 0.018, UP, out, 0.215, 0.80, 5, pearl if i % 2 else ivory, rows=3,
                  depth=0.034, cup=0.20)
        k.ellipsoid(V((x, 6.125, _front(x))) + out * 0.022, (0.022, 0.018, 0.014), brass, 6, 4)
    # Stair landings: a moulded pier beside each opening takes the stringer,
    # the newel stands on it. Corbels carry the bow on the transom ends.
    for s in (-1, 1):
        for x in (2.635, 4.015):
            c = V((s * x, 6.235, -10.13))
            k.rbox(c, (0.255, 0.53, 0.32), enamel, 0.03, seg=2)
            k.rbox(c + UP * 0.275, (0.29, 0.05, 0.355), brass, 0.02, seg=2)
            k.rbox(c - UP * 0.275, (0.28, 0.045, 0.345), brass, 0.018, seg=2)
            k.ellipsoid(c - UP * 0.32, (0.05, 0.045, 0.05), brass, 12, 6)
            if x < 3:
                k.scallop(c + V((0, -0.17, 0.168)), UP, Z, 0.30, 0.42, 4, pearl, rows=3, depth=0.014, cup=0.10)
        k.lathe(V((s * 2.335, 5.52, -10.03)),
                [(0.0, 0.0), (0.045, 0.02), (0.05, 0.06), (0.10, 0.09), (0.165, 0.11), (0.172, 0.13), (0.172, 0.34), (0.165, 0.36),
                 (0.11, 0.385), (0.085, 0.42), (0.11, 0.47), (0.16, 0.50), (0.16, 0.54), (0.0, 0.54)], brass, 20)

    # Balustrade in the mezzanine's language: turned newels, sunburst bays.
    def z_rail(x):
        return -10.18 + 0.38 * (1 - min(1.0, abs(x) / 2.70) ** 4)

    def newel(x, z, y, top, knob):
        h = top - y
        k.lathe(V((x, y, z)), [(0.0, 0.0), (0.075, 0.0), (0.075, 0.06), (0.05, 0.10), (0.04, 0.16), (0.048, h * 0.5),
                               (0.04, h - 0.16), (0.062, h - 0.11), (0.066, h - 0.04), (0.082, h - 0.01), (0.082, h),
                               (0.0, h)], brass, 12)
        if knob:
            k.ellipsoid(V((x, top + 0.075, z)), (0.07, 0.08, 0.07), glow, 14, 8)

    TOP = 7.45      # the lamps of interior.gd stand here
    RAIL = 7.36
    for s in (-1, 1):
        for x in (2.70, 3.95):
            newel(s * x, -10.18, 6.52, TOP, False)
        newel(s * 4.30, -10.18, FLOOR, TOP, False)
        # Return along each end to the hanger at the back edge.
        ends = [V((s * 3.95, 0, -10.18)), V((s * 4.30, 0, -10.18)), V((s * 4.30, 0, -10.86))]
        for a, b in zip(ends, ends[1:]):
            for y, r in ((RAIL, 0.042), (6.56, 0.024)):
                k.tube([a + UP * y, b + UP * y], r, brass, 8)
            for t in ((0.5,) if a.x != b.x else (0.2, 0.4, 0.6, 0.8)):
                p = a.lerp(b, t)
                k.tube([p + UP * 6.56, p + UP * RAIL], 0.014, brass, 6)
    posts = [-2.70, -1.62, -0.54, 0.54, 1.62, 2.70]
    for x in posts[1:-1]:
        newel(x, z_rail(x), FLOOR, 7.42, True)
    line = [-2.70 + 5.4 * i / 40 for i in range(41)]
    for y, r in ((RAIL, 0.046), (6.55, 0.026)):
        k.tube([V((x, y, z_rail(x))) for x in line], r, brass, 9)
    for a, b in zip(posts, posts[1:]):
        def spot(u, y):   # follows the bow, u in -1..1 across the bay
            x = (a + b) / 2 + u * (b - a - 0.18) / 2
            return V((x, y, z_rail(x)))
        for j in range(9):
            ang = pi * (j + 0.5) / 9
            k.tube([spot(0.0, 6.57), spot(cos(ang) * 0.97, 6.57 + 0.70 * sin(ang))], [0.015, 0.010], brass, 5)
        k.tube([spot(cos(pi * q / 18), 6.57 + 0.72 * sin(pi * q / 18)) for q in range(19)], 0.017, brass, 6)
        c = spot(0.0, 6.575)
        out = V((-(z_rail(c.x + .01) - z_rail(c.x - .01)) / .02, 0, 1)).normalized()
        k.scallop(c + out * 0.022, UP, out, 0.17, 1.1, 5, pearl, rows=2, depth=0.012, cup=0.10)
        k.scallop(c - out * 0.022, UP, -out, 0.17, 1.1, 5, pearl, rows=2, depth=0.012, cup=0.10)
    # Hangers from the end beam to the back edge, with Deco collars.
    for s in (-1, 1):
        for x in (2.30, 4.30):
            foot = V((s * x, FLOOR, -10.86))
            k.tube([foot, V((s * x, 7.52, -10.88))], 0.032, brass, 10)
            for y in (0.0, 0.92, 1.04):
                k.lathe(foot + UP * y, [(0.0, 0.0), (0.07, 0.0), (0.075, 0.025), (0.045, 0.06), (0.0, 0.06)], brass, 12)
    # Coral garlands: swags along the bow, knotted at gilt shells.
    knots = [-2.16, -1.08, 0.0, 1.08, 2.16]
    for a, b in zip(knots, knots[1:]):
        path = []
        for i in range(21):
            t = i / 20
            x = a + (b - a) * t
            sag = 0.27 * (1 - (2 * t - 1) ** 2)
            path.append(V((x, 6.055 - sag + 0.012 * sin(i * 2.1), _front(x) + 0.055 + 0.012 * cos(i * 1.7))))
        k.tube(path, 0.021, coral, 7)
        for i in range(1, 20, 2):
            down = V((0.45 * (1 if i % 4 == 1 else -1), -1.0 if i % 4 == 1 else 0.45, 0.3)).normalized()
            _coral_sprig(k, path[i], down, rng.uniform(0.09, 0.15), coral if i % 3 else ivory, glow, rng)
    for x in knots:
        c = V((x, 6.075, _front(x) + 0.05))
        k.lathe(c - Z * 0.045, [(0.0, 0.06), (0.05, 0.05), (0.062, 0.03), (0.062, 0.0), (0.0, 0.0)], brass, 16, axis=Z)
        k.shell_solid(c + V((0, 0.045, 0.012)), -UP, Z, 0.17, 0.85, 5, pearl, thick=0.014, cup=0.2)
        k.ellipsoid(c + V((0, -0.155, 0.03)), (0.026, 0.034, 0.026), glow, 10, 6)
    obj = k.build("GalleryBridge")
    for p in k.v:
        assert p.y >= 5.5, ("below the old garlands", tuple(p))
        # The arch over the door (r 0.174 around z -10.955) keeps its crown.
        arch = abs(((p.x / 2.04) ** 2 + ((p.y - 4.13) / 2.64) ** 2) ** 0.5 - 1) < 0.10 and p.y > 4.13
        assert not (arch and p.z < -10.77), ("inside the door arch", tuple(p))
    export(obj, "tidal_gallery_bridge.glb", (-4.45, 5.5, -11.02), (4.45, 7.62, -9.5), 25000)


BUILDERS = {f.__name__: f for f in (tidal_globe_lamp, tidal_pearl_showcase, tidal_gallery_bridge)}

if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else BUILDERS:
        BUILDERS[name]()
