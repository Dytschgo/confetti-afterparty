"""Low-tide crossing of the Tidal Observatory: a sluice gate, a glass walk over
the seabed, a small sea dome with a giant clam, and the sign that names the exit.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -noaudio \
    --python-exit-code 1 -P scripts/blender/tidal_crossing.py [-- tidal_crossing tidal_exit_marquee]

Godot metres, +Y up. The crossing's origin is the middle of the hull edge at
hall floor level: +Z looks into the hall and the walk leads along -Z.
game/scale/maps/tidal/crossing.gd repeats DECK(), HALF and the dome numbers.
"""
from math import cos, sin, pi, tau
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_tidal_reef import Kit, V, UP, X, Z, bez, taper, finish, reset, export, smooth
from polish_tidal import face_out

DOME_Z, DOME_R, SINK = -6.9, 2.25, 0.60
TUBE_R, MOUTH = 1.16, -4.95


def deck(z):
    return -SINK * smooth(0.5, 4.2, -z)


def arch(z, r=TUBE_R, n=20, low=0.12):
    """Tube section from one floor edge over the top to the other."""
    c = V((0, deck(z) + 1.12, z))
    a0 = -0.86 + low
    return [c + V((r * cos(a0 + (pi - 2 * a0) * i / n), r * sin(a0 + (pi - 2 * a0) * i / n), 0)) for i in range(n + 1)]


def tidal_crossing():
    reset()
    k = Kit()
    enamel = k.mat(finish("CrossingEnamel", "154065", 0.3, 0.32))
    oil = k.mat(finish("CrossingOil", "112440", 0.25, 0.4))
    brass = k.mat(finish("CrossingBrass", "e2a24e", 0.92, 0.26))
    gilt = k.mat(finish("CrossingGilt", "ffdc8c", 0.92, 0.2))
    carpet = k.mat(finish("CrossingCarpet", "8c2f4d", 0.0, 0.85))
    ivory = k.mat(finish("CrossingIvory", "f4e6cf", 0.1, 0.4, 0.15, double=True))
    pearl = k.mat(finish("CrossingPearl", "ffc2dc", 0.2, 0.25, 0.45, double=True))
    glow = k.mat(finish("CrossingGlow", "fff1d6", 0.0, 0.3, 2.1))
    sea = k.mat(finish("CrossingSea", "7ef4ff", 0.0, 0.3, 2.0))

    # ---- portal: two fluted pylons and a stepped lintel in the window bay
    for s in (-1, 1):
        k.rbox((s * 0.88, 1.33, -0.17), (0.34, 2.66, 0.40), enamel, 0.03, seg=2)
        for j in range(4):
            x = s * (0.775 + 0.07 * j)
            k.tube([V((x, 0.42, 0.035)), V((x, 2.12, 0.035))], 0.021, brass, 8)
        for y, h, g in ((0.14, 0.28, 0.05), (2.30, 0.12, 0.035)):
            k.rbox((s * 0.88, y, -0.16), (0.34 + g, h, 0.40 + g), brass, 0.02, seg=2)
        k.scallop(V((s * 0.88, 0.30, 0.055)), UP, Z, 0.24, 0.8, 5, pearl, rows=3, depth=0.02, cup=0.12)
        # Lamp on a small bracket at each side.
        k.tube(bez((s * 0.88, 1.95, 0.05), (s * 0.88, 1.92, 0.13), (s * 0.88, 1.98, 0.18), (s * 0.88, 2.06, 0.18), 7), 0.018, brass, 7)
        k.ellipsoid(V((s * 0.88, 2.13, 0.18)), (0.07, 0.08, 0.07), glow, 16, 9)
        # Guide rails for the gate, up the outside of the glass.
        k.rbox((s * 0.80, 2.45, -0.30), (0.07, 4.9, 0.12), brass, 0.015, seg=2)
        k.ellipsoid(V((s * 0.80, 4.93, -0.30)), (0.07, 0.07, 0.07), gilt, 12, 7)
    k.rbox((0, 4.90, -0.30), (1.6, 0.09, 0.12), brass, 0.015, seg=2)
    # The winch that lifts it: a drum between two wheels, its chains, a fan above.
    k.tube([V((-0.52, 4.72, -0.30)), V((0.52, 4.72, -0.30))], 0.085, enamel, 14)
    for s in (-1, 1):
        ring = [V((s * 0.56, 4.72 + 0.20 * cos(a), -0.30 + 0.20 * sin(a))) for a in (tau * i / 20 for i in range(21))]
        k.tube(ring, 0.026, gilt, 7)
        for i in range(3):
            a = pi * i / 3
            k.tube([V((s * 0.56, 4.72 + 0.20 * cos(a), -0.30 + 0.20 * sin(a))),
                    V((s * 0.56, 4.72 - 0.20 * cos(a), -0.30 - 0.20 * sin(a)))], 0.014, brass, 6)
        k.tube([V((s * 0.40, 4.70, -0.215)), V((s * 0.40, 2.86, -0.215))], 0.018, gilt, 6)
        k.tube([V((s * 0.76, 4.42, -0.30)), V((s * 0.62, 4.60, -0.30)), V((s * 0.44, 4.86, -0.30))], 0.026, brass, 7)
    for y in (3.55, 4.20):
        k.rbox((0, y, -0.30), (1.54, 0.05, 0.07), brass, 0.012, seg=2)
    k.scallop(V((0, 4.76, -0.225)), UP, Z, 0.52, 1.15, 7, ivory, rows=3, depth=0.03, cup=0.10)
    k.rbox((0, 2.52, -0.155), (2.10, 0.30, 0.37), enamel, 0.03, seg=2)
    k.rbox((0, 2.70, -0.155), (2.16, 0.07, 0.43), brass, 0.02, seg=2)
    k.rbox((0, 2.355, -0.15), (1.46, 0.05, 0.42), brass, 0.015, seg=2)
    # Shell crest between two waves on the lintel.
    k.scallop(V((0, 2.70, 0.05)), UP, Z, 0.46, 1.25, 9, ivory, rows=4, depth=0.035, cup=0.12)
    k.ellipsoid(V((0, 2.74, 0.10)), (0.05, 0.05, 0.04), glow, 14, 8)
    for s in (-1, 1):
        k.tube([V((s * (0.30 + 0.62 * t), 2.80 + 0.10 * sin(t * 9.4) * (1 - t), 0.02)) for t in (i / 24 for i in range(25))],
               taper(0.034, 0.012, 25), gilt, 7)

    # ---- the walk: plated keel, carpet, side coves, ribs and rails
    zs = [-0.02 - i * (4.93 / 22) for i in range(23)]
    under = [[V((x, deck(z) + y, z)) for x, y in ((-0.98, 0.0), (-1.06, -0.05), (-1.06, -0.16), (-0.72, -0.34), (0.72, -0.34),
                                                  (1.06, -0.16), (1.06, -0.05), (0.98, 0.0))] for z in zs]
    k.sheet(under, oil, False)
    k.sheet([[V((x, deck(z) + 0.0, z)) for x in (-0.98, -0.49, 0.0, 0.49, 0.98)] for z in zs], enamel)
    k.sheet([[V((x, deck(z) + 0.012, z)) for x in (-0.50, 0.0, 0.50)] for z in zs], carpet)
    for s in (-1, 1):
        k.tube([V((s * 0.52, deck(z) + 0.012, z)) for z in zs], 0.014, gilt, 6)
        k.tube([V((s * 0.93, deck(z) + 0.035, z)) for z in zs], 0.018, sea, 6)
        k.tube([V((s * 0.985, deck(z) + 0.90, z)) for z in zs[1:]], 0.026, brass, 8)
        k.tube([V((s * 1.01, deck(z) + 0.02, z)) for z in zs], 0.045, brass, 8)
    for i in range(6):
        z = -0.42 - i * 0.905
        k.tube(arch(z, TUBE_R + 0.02, 26), 0.046, enamel, 9)
        k.tube(arch(z, TUBE_R - 0.028, 26), 0.02, brass, 7)
        top = V((0, deck(z) + 1.12 + TUBE_R - 0.05, z))
        k.lathe(top, [(0, 0.0), (0.09, 0.0), (0.08, 0.035), (0.045, 0.05), (0, 0.05)], brass, 14, axis=-UP)
        k.ellipsoid(top - UP * 0.075, (0.05, 0.045, 0.05), glow, 14, 8)
        for s in (-1, 1):
            k.tube([V((s * 1.02, deck(z), z)), V((s * 0.985, deck(z) + 0.90, z))], 0.02, brass, 7)
    # Crown and shoulder stringers bind the ribs.
    for a in (pi / 2, 0.75, pi - 0.75):
        k.tube([V((TUBE_R * cos(a), deck(z) + 1.12 + TUBE_R * sin(a), z)) for z in zs[1:]], 0.018, brass, 7)

    # ---- dome: a stepped plinth on the seabed, ribs, ring rail, collar
    c = V((0, -SINK, DOME_Z))
    k.lathe(c, [(0, 0.0), (DOME_R - 0.08, 0.0), (DOME_R + 0.10, 0.0), (DOME_R + 0.16, -0.06), (DOME_R + 0.16, -0.20),
                (DOME_R - 0.05, -0.34), (DOME_R - 0.30, -0.42), (1.30, -0.62), (1.05, -1.3), (1.5, -1.62), (0, -1.62)], enamel, 56)
    k.torus(c + UP * 0.0, DOME_R + 0.10, 0.035, brass, UP, 56, 8)
    k.torus(c - UP * 0.22, DOME_R + 0.14, 0.03, brass, UP, 56, 8)
    # Shell mosaic floor: a ring of ivory and pearl petals round the clam.
    for j in range(20):
        a = tau * j / 20
        d = V((cos(a), 0, sin(a)))
        side = V((-sin(a), 0, cos(a)))
        base = c + UP * 0.006
        pts = [base + d * r + side * r * tau / 40 * w for r, w in ((1.02, -0.92), (1.62, -0.92), (1.74, 0.0), (1.62, 0.92), (1.02, 0.92))]
        k.poly(pts, [(4, 3, 2, 1, 0)], pearl if j % 2 else ivory, False)
    for r in (0.98, 1.80):
        k.torus(c + UP * 0.006, r, 0.014, gilt, UP, 56, 6)
    k.torus(c + UP * 0.03, DOME_R - 0.10, 0.02, sea, UP, 56, 6)
    gap = 0.52   # half angle of the opening towards the walk
    for y, r in ((0.90, 0.032), (0.48, 0.016)):
        k.tube([c + V((sin(a) * (DOME_R - 0.10), y, cos(a) * (DOME_R - 0.10)))
                for a in (gap + (tau - 2 * gap) * i / 60 for i in range(61))], r, brass, 8)
    ribs = 12
    for j in range(ribs):
        a = tau * (j + 0.5) / ribs
        d = V((sin(a), 0, cos(a)))
        blocked = min(a, tau - a) < 0.6
        curve = [c + d * (DOME_R * cos(t)) + UP * (0.62 + 2.02 * sin(t)) for t in (pi / 2 * i / 14 for i in range(15))]
        curve = curve[:-1] + [c + d * 0.22 + UP * 2.62]
        if not blocked:
            curve = [c + d * DOME_R] + curve
        else:
            # Over the walk a rib springs from the brass ring instead of the floor.
            curve = [c + d * (DOME_R * cos(0.62)) + UP * (0.62 + 2.02 * sin(0.62))] + curve[7:]
        k.tube(curve, 0.04, enamel, 8)
        k.tube([p - (p - (c + UP * 0.9)).normalized() * 0.045 for p in curve], 0.016, brass, 6)
    for t in (0.0, 0.62):
        ring = [c + V((sin(a) * DOME_R * cos(t), 0.62 + 2.02 * sin(t), cos(a) * DOME_R * cos(t))) for a in
                ((gap + 0.12 if t == 0 else 0) + (tau - (2 * gap + 0.24 if t == 0 else 0)) * i / 60 for i in range(61))]
        k.tube(ring, 0.03, brass, 8)
    for j in range(ribs):
        a = tau * (j + 0.5) / ribs
        k.ellipsoid(c + V((sin(a) * DOME_R * cos(0.62), 0.62 + 2.02 * sin(0.62), cos(a) * DOME_R * cos(0.62))), (0.075, 0.075, 0.075), gilt, 12, 8)
    k.lathe(c + UP * 2.58, [(0, 0.10), (0.20, 0.08), (0.30, 0.0), (0.30, -0.05), (0.16, -0.10), (0.10, -0.20), (0, -0.21)], brass, 28)
    k.ellipsoid(c + UP * 2.27, (0.13, 0.14, 0.13), glow, 20, 12)
    # Collar where the tube opens into the dome.
    k.tube(arch(MOUTH, TUBE_R + 0.03, 30), 0.075, brass, 10)
    # Two benches with scallop backs, clear of the way to the clam.
    for s in (-1, 1):
        a = s * 1.75
        d = V((sin(a), 0, cos(a)))
        side = V((cos(a), 0, -sin(a)))
        at = c + d * 1.80
        k.rbox(at + UP * 0.40, (0.92, 0.10, 0.34), carpet, 0.04, axes=(side, UP, d), seg=3)
        k.rbox(at + UP * 0.33, (0.96, 0.05, 0.38), brass, 0.015, axes=(side, UP, d), seg=2)
        for q in (-0.36, 0.36):
            k.lathe(at + side * q, [(0, 0), (0.07, 0), (0.05, 0.05), (0.03, 0.16), (0.05, 0.31), (0, 0.31)], brass, 12)
    # Pedestal for the clam.
    k.lathe(c, [(0, 0.0), (0.62, 0.0), (0.62, 0.05), (0.50, 0.09), (0.44, 0.20), (0.50, 0.40), (0.60, 0.46), (0.60, 0.51), (0, 0.51)], enamel, 40)
    for y, r in ((0.055, 0.60), (0.485, 0.60)):
        k.torus(c + UP * y, r, 0.022, gilt, UP, 40, 7)
    hull = k.build("CrossingHull")

    # ---- glass, one mesh; crossing.gd gives it the hall's own acrylic
    g = Kit()
    glass = g.mat(finish("CrossingGlass", "66e9f6", 0.0, 0.1, 0.0, 0.2, double=True))
    g.sheet([arch(z, TUBE_R, 24) for z in zs], glass)
    rows = [[c + V((sin(a) * DOME_R * cos(t), 0.62 + 2.02 * sin(t), cos(a) * DOME_R * cos(t)))
             for a in (tau * i / 60 for i in range(61))] for t in (pi / 2 * i / 12 for i in range(12))]
    # The first rows leave the mouth of the tube open.
    # One shared skin: loose panes would each catch the light as a flat square.
    panes = []
    for i in range(len(rows) - 1):
        for j in range(60):
            a = tau * (j + 0.5) / 60
            if min(a, tau - a) < gap + 0.03 and rows[i][j].y < deck(MOUTH) + 1.95:
                continue
            here, up = i * 60, (i + 1) * 60
            panes.append((here + j, here + (j + 1) % 60, up + (j + 1) % 60, up + j))
    g.poly([p for row in rows for p in row[:60]], panes, glass)
    g.sheet([[c + V((sin(a) * DOME_R, y, cos(a) * DOME_R)) for a in (gap + (tau - 2 * gap) * i / 56 for i in range(57))]
             for y in (0.0, 0.62)], glass)
    pane = g.build("CrossingGlass")

    # ---- sluice gate, origin at its own foot
    s_ = Kit()
    steel = s_.mat(finish("GateSteel", "1b5170", 0.55, 0.34))
    gb = s_.mat(finish("GateBrass", "e2a24e", 0.92, 0.26))
    gi = s_.mat(finish("GateIvory", "f4e6cf", 0.1, 0.4, 0.15, double=True))
    port = s_.mat(finish("GatePort", "39c4dd", 0.0, 0.12, 0.55))
    s_.rbox((0, 1.17, -0.30), (1.48, 2.32, 0.09), steel, 0.02, seg=2)
    for y in (0.10, 0.78, 1.56, 2.26):
        s_.rbox((0, y, -0.245), (1.46, 0.09, 0.05), gb, 0.015, seg=2)
        for x in (-0.6, -0.36, -0.12, 0.12, 0.36, 0.6):
            s_.ellipsoid(V((x, y, -0.215)), (0.018, 0.018, 0.012), gi, 8, 5)
    s_.torus(V((0, 1.17, -0.24)), 0.27, 0.045, gb, Z, 40, 9)
    s_.lathe(V((0, 1.17, -0.262)), [(0, 0.03), (0.12, 0.026), (0.26, 0.0)], port, 32, axis=Z)
    for j in range(8):
        a = tau * j / 8
        s_.ellipsoid(V((0.27 * cos(a), 1.17 + 0.27 * sin(a), -0.195)), (0.02, 0.02, 0.014), gi, 8, 5)
    for s in (-1, 1):     # chased waves either side of the port
        for y in (1.0, 1.17, 1.34):
            s_.tube([V((s * (0.36 + 0.32 * t), y + 0.03 * sin(t * 12.5), -0.25)) for t in (i / 16 for i in range(17))], 0.012, gb, 6)
        s_.tube([V((s * 0.45, 2.30, -0.30)), V((s * 0.45, 2.50, -0.30))], 0.02, gb, 8)
    gate = s_.build("CrossingGate")

    # ---- giant clam: base and lid share the hinge at the back
    def shell(name, up):
        m = Kit()
        out = m.mat(finish("ClamOuter", "e9d3c0", 0.05, 0.55, double=True))
        ledge = m.mat(finish("ClamLedge", "c08f86", 0.05, 0.5, double=True))
        mantle = m.mat(finish("ClamMantle", "2fb6c9", 0.05, 0.3, 0.25, double=True))
        inner = m.mat(finish("ClamNacre", "ffe4f2", 0.25, 0.18, 0.3, double=True))
        n, r = 48, 11

        def skin(scale, drop, lift):
            grid = []
            for i in range(r + 1):
                t = i / r
                row = []
                for j in range(n + 1):
                    a = pi * j / n
                    fold = 1 + 0.10 * t * abs(sin(a * 4.5)) - 0.03
                    zig = 0.055 * t ** 3 * cos(a * 9)
                    x, z = 0.62 * t * scale * fold * cos(a) * 1.08, 0.74 * t * scale * fold * sin(a)
                    # Both shells meet at the hinge and again at the lip.
                    bowl = drop * sin(pi * t ** 0.85) * (0.90 + 0.22 * abs(sin(a * 4.5)))
                    row.append(V((x, up * (lift + bowl) + zig, z)))
                grid.append(row)
            return grid
        # Hinge at z 0, lip towards +Z. The bowl bulges down (base) or up (lid).
        s1 = skin(1.0, 0.30, 0.0)
        s2 = skin(0.93, 0.24, 0.0)
        # Growth rings: every few rows a darker ledge.
        for i in range(r):
            m.sheet(s1[i:i + 2], ledge if i in (4, 6, 8, 10) else out)
        m.sheet(s2, inner)
        m.sheet([s1[-1], [(p + q) / 2 + UP * (-up) * 0.03 for p, q in zip(s1[-1], s2[-1])], s2[-1]], mantle)
        for j in range(0, n + 1, 3):
            p = (s1[-1][j] + s2[-1][j]) / 2
            m.ellipsoid(p - UP * up * 0.012, (0.028, 0.022, 0.028), mantle, 8, 5)
        m.ellipsoid(V((0, 0, -0.02)), (0.22, 0.07, 0.07), out, 14, 8)
        return m.build(name)
    # In place: hinge towards the far glass, 0.80 above the floor.
    base = shell("ClamBase", -1)
    lid = shell("ClamLid", 1)
    p = Kit()
    orb = p.mat(finish("ClamPearl", "ffe9f4", 0.35, 0.14, 0.22))
    p.ellipsoid(V(), (0.15, 0.15, 0.15), orb, 28, 16)
    export([hull, pane, gate, base, lid, p.build("ClamPearl")], "tidal_crossing.glb", (-2.5, -2.3, -9.4), (2.5, 5.4, 1.1), 52000)


def tidal_exit_marquee():
    """Origin: middle of the board, which faces +Z. Stands off the tank ring."""
    reset()
    k = Kit()
    enamel = k.mat(finish("MarqueeEnamel", "0f2f52", 0.3, 0.3))
    brass = k.mat(finish("MarqueeBrass", "e2a24e", 0.92, 0.26))
    glow = k.mat(finish("MarqueeGlow", "fff1d6", 0.0, 0.3, 2.0))
    pearl = k.mat(finish("MarqueePearl", "ffc2dc", 0.2, 0.25, 0.45, double=True))
    w, h = 1.42, 0.31
    # Stepped deco board with rounded ends.
    k.rbox((0, 0, 0), (2 * w, 2 * h, 0.07), enamel, 0.03, seg=3)
    k.rbox((0, 0, -0.012), (2 * w + 0.22, 2 * h - 0.18, 0.055), brass, 0.025, seg=2)
    edge = [(-w + 0.02, -h + 0.02), (w - 0.02, -h + 0.02), (w - 0.02, h - 0.02), (-w + 0.02, h - 0.02)]
    k.loop([V((x, y, 0.036)) for x, y in edge], 0.016, brass, 6)
    k.scallop(V((0, h - 0.02, 0.0)), UP, Z, 0.24, 1.3, 7, pearl, rows=3, depth=0.02, cup=0.12)
    k.scallop(V((0, h - 0.02, -0.01)), UP, -Z, 0.24, 1.3, 7, pearl, rows=3, depth=0.02, cup=0.12)
    n = 13
    for i in range(n):
        x = (-1 + 2 * i / (n - 1)) * (w - 0.10)
        if abs(x) > 0.27:
            k.lathe(V((x, h, 0.0)), [(0, 0.03), (0.026, 0.026), (0.03, 0.0), (0, 0)], brass, 8)
            k.ellipsoid(V((x, h + 0.055, 0.0)), (0.034, 0.036, 0.034), glow, 12, 7)
        k.ellipsoid(V((x, -h - 0.012, 0.012)), (0.02, 0.02, 0.02), glow, 8, 5)
    # A curved arrow at each end leads the eye round the tank.
    for s in (-1, 1):
        for y in (0.0,):
            path = [V((s * (1.08 + 0.17 * sin(t * pi / 2)), y - 0.10 + 0.13 * (1 - cos(t * pi / 2)), 0.045)) for t in (i / 8 for i in range(9))]
            k.tube(path, 0.02, glow, 7)
            tip = path[-1] + V((0, 0.10, 0))
            k.slab([(-0.075, 0.0), (0.075, 0.0), (0.0, 0.12)], tip - UP * 0.10, X, UP, 0.03, glow)
    board = k.build("ExitMarquee")
    # Two brackets to the tank behind it.
    k = Kit()
    brass = k.mat(finish("MarqueeBrass", "e2a24e", 0.92, 0.26))
    for s in (-1, 1):
        k.tube(bez((s * 0.7, -0.05, -0.03), (s * 0.7, -0.05, -0.16), (s * 0.68, -0.18, -0.30), (s * 0.66, -0.20, -0.64), 8), 0.024, brass, 8)
        k.ellipsoid(V((s * 0.66, -0.20, -0.66)), (0.07, 0.07, 0.035), brass, 14, 7)
    brackets = k.build("ExitBrackets")
    # Rods for the second sign, which hangs from the vault rib at z 3.67. It is
    # drawn at 0.8 of this size, 3.75 m up at x -11.0 (see crossing.gd).
    k = Kit()
    brass = k.mat(finish("MarqueeBrass", "e2a24e", 0.92, 0.26))
    for x, top in ((-0.70, 7.95), (0.70, 8.80)):
        k.tube([V((x, 0.28, -0.01)), V((x, top, -0.01))], 0.017, brass, 8)
        k.lathe(V((x, 0.29, -0.01)), [(0, 0.0), (0.05, 0.0), (0.05, 0.03), (0.028, 0.07), (0, 0.09)], brass, 14)
        for y in (2.6, 5.2):
            k.ellipsoid(V((x, y, -0.01)), (0.035, 0.05, 0.035), brass, 10, 7)
    rods = k.build("ExitRods")
    export([board, brackets, rods], "tidal_exit_marquee.glb", (-1.6, -0.45, -0.72), (1.6, 8.9, 0.12), 9000)


if __name__ == "__main__":
    builders = {f.__name__: f for f in (tidal_crossing, tidal_exit_marquee)}
    for name in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else builders:
        builders[name]()
