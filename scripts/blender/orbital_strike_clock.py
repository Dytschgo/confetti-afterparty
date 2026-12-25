"""Working parts of the Orbital Pavilion's two clocks: the great eclipse dial
and the compass clock in the middle of the floor.
Run blender -b --factory-startup --python-exit-code 1 --python scripts/blender/orbital_strike_clock.py

Every part is modelled round the origin, face towards +Z, twelve towards +Y.
The game lays the floor parts flat. Metres.
"""
import sys
from math import cos, sin, tau, pi
from pathlib import Path
import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import bevel, cylinder, lathe, material, merge, mesh, tube_ring

ROOT = Path(__file__).resolve().parents[2]
F = (0, 0, 1)
ROMAN = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]


def at_hour(hour, r):
    a = tau * hour / 12
    return r * sin(a), r * cos(a), a


def plate(name, outline, z, depth, finish, rounding=0.0):
    """Solid of a counterclockwise outline, from z to z+depth."""
    n = len(outline)
    vs = [(x, y, z) for x, y in outline] + [(x, y, z + depth) for x, y in outline]
    faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    obj = mesh(name, vs, faces, finish)
    bevel(obj, rounding)
    return obj


def turned(outline, a, x=0.0, y=0.0):
    c, s = cos(a), sin(a)
    return [(x + px * c + py * s, y - px * s + py * c) for px, py in outline]


def bar(x0, y0, x1, y1, w):
    dx, dy = x1 - x0, y1 - y0
    n = (dx * dx + dy * dy) ** 0.5
    ux, uy = -dy / n * w / 2, dx / n * w / 2
    return [(x0 - ux, y0 - uy), (x1 - ux, y1 - uy), (x1 + ux, y1 + uy), (x0 + ux, y0 + uy)]


def figure(text, size, x, y, a, z, depth, finish):
    """Roman figure with slab serifs, upright at twelve and radial elsewhere."""
    wide = {"I": 0.30, "V": 0.78, "X": 0.78}
    total = sum(wide[c] for c in text)
    squeeze = min(1.0, 1.62 / total)
    pen = -total / 2
    parts = []
    k = size * squeeze
    h = size / 2
    for c in text:
        left, right = pen * k, (pen + wide[c]) * k
        mid = (left + right) / 2
        thick, thin = 0.17 * k, 0.085 * k
        inset = 0.12 * k
        if c == "I":
            strokes = [bar(mid, -h, mid, h, thick)]
        elif c == "V":
            strokes = [bar(left + inset, h, mid, -h, thick), bar(mid, -h, right - inset, h, thin)]
        else:
            strokes = [bar(left + inset, h, right - inset, -h, thick), bar(left + inset, -h, right - inset, h, thin)]
        for j, s in enumerate(strokes):
            # The crossing strokes stand on two levels, so no faces coincide.
            parts.append(plate("Stroke", turned(s, a, x, y), z, depth * (1 + 0.12 * j), finish))
        pen += wide[c]
    for edge in (-1, 1):
        half = total * k / 2
        s = bar(-half, edge * h, half, edge * h, 0.075 * k)
        parts.append(plate("Serif", turned(s, a, x, y), z, depth * 1.27, finish))
    return parts


def star(r, inner, points, x, y, a, z, depth, finish):
    outline = [(rad * -sin(pi * i / points), rad * cos(pi * i / points))
               for i in range(2 * points) for rad in [r if i % 2 == 0 else inner]]
    return plate("Star", turned(outline, a, x, y), z, depth, finish, 0.004)


def crescent(r, x, y, z, depth, finish, n=26):
    """Moon opening towards the tip of the hand."""
    outer = [(x + r * cos(t), y + r * sin(t)) for t in [pi * 0.80 + 1.4 * pi * i / n for i in range(n + 1)]]
    cx, cr = r * 0.34, r * 0.80
    x0, y0 = outer[0]
    x1, y1 = outer[-1]
    from math import atan2
    a0, a1 = atan2(y1 - y - cx, x1 - x), atan2(y0 - y - cx, x0 - x)
    if a1 > a0:
        a1 -= tau
    cr = ((x0 - x) ** 2 + (y0 - y - cx) ** 2) ** 0.5
    inner = [(x + cr * cos(a0 + (a1 - a0) * i / n), y + cx + cr * sin(a0 + (a1 - a0) * i / n)) for i in range(1, n)]
    return outer + inner, z, depth, finish


def strip(name, outline, z, depth, finish):
    """A crescent is concave: skin it as a strip between its two arcs."""
    n = len(outline)
    half = n // 2 + 1
    outer, inner = outline[:half], [outline[0]] + outline[half:][::-1] + [outline[half - 1]]
    vs = [(x, y, d) for d in (z, z + depth) for x, y in outer + inner]
    m, k = len(outer), 2 * len(outer)
    faces = []
    for i in range(m - 1):
        a, b, c, d = i, i + 1, m + i + 1, m + i
        faces += [(k + a, k + b, k + c, k + d), (d, c, b, a), (b, a + 0, k + a, k + b)[::-1], (d, c, k + c, k + d)[::-1]]
    obj = mesh(name, vs, faces, finish)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def hand(name, hub, tip, width, z, thick, body, spine, glow, moon_at, moon_r):
    """A Breguet-like hand: blade, crescent moon and a star at the point."""
    parts = []
    neck = moon_at - moon_r * 0.96
    parts.append(plate("Blade", [(-width * 0.34, hub), (width * 0.34, hub), (width * 0.5, neck), (-width * 0.5, neck)],
                       z, thick, body, thick * 0.22))
    parts.append(plate("Ridge", [(-width * 0.10, hub + width), (width * 0.10, hub + width), (width * 0.13, neck), (-width * 0.13, neck)],
                       z + thick * 0.9, thick * 0.42, glow))
    parts.append(strip("Moon", crescent(moon_r, 0, moon_at, z, thick, body)[0], z, thick * 1.12, body))
    base = moon_at - moon_r * 0.52
    parts.append(plate("Point", [(-width * 0.44, base), (width * 0.44, base), (width * 0.30, tip - width * 2.2), (0, tip), (-width * 0.30, tip - width * 2.2)],
                       z, thick * 0.94, spine, thick * 0.2))
    parts.append(plate("Glow", [(-width * 0.17, base + width * 0.35), (width * 0.17, base + width * 0.35), (0, tip - width * 0.9)],
                       z + thick * 0.86, thick * 0.4, glow))
    return parts


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ink = material("Dial ink", "0D1733", .35, .32, .05)
    brass = material("Dial brass", "F0B45C", .72, .27, .22)
    rose = material("Rose gold", "D98A54", .75, .30, .12)
    pearl = material("Lit pearl", "FFF3CF", .02, .35, 1.7)
    ice = material("Strike ice", "57EBFF", .05, .30, 2.0)
    figures = material("Figures", "FFE9B0", .10, .38, .4)
    lapis = material("Floor lapis", "24356F", .25, .26, .06)

    made = []
    medals = []
    dial_figures = []
    for i, text in enumerate(ROMAN):
        x, y, a = at_hour(i, 3.30)
        big = i % 3 == 0
        r = 0.47 if big else 0.41
        medals.append(cylinder("Medal", (x, y, 0.03), F, r, 0.10, ink, 40, False))
        medals.append(tube_ring("Rim", (x, y, 0.085), F, r, 0.036 if big else 0.028, brass, 44, 6))
        # Upright figures: read across the hall, not round the dial.
        dial_figures += figure(text, 0.46 if big else 0.40, x, y, 0.0, 0.078, 0.034, figures)
    made.append(merge("DialMedals", medals))
    made.append(merge("DialFigures", dial_figures))
    made.append(merge("DialHand", hand("DialHand", 1.30, 4.10, 0.30, 0.0, 0.10, brass, rose, pearl, 2.42, 0.36)))

    # The strike marker: a lit ring that settles round the figure of the hour,
    # with four darts, so it never covers the figure itself.
    mark = [tube_ring("Halo", (0, 0, 0.10), F, 0.575, 0.050, ice, 56, 8),
            tube_ring("Bezel", (0, 0, 0.075), F, 0.655, 0.026, brass, 56, 6)]
    for i in range(4):
        dart = [(-0.085, 0.66), (0.085, 0.66), (0, 0.84)]
        mark.append(plate("Dart", turned(dart[::1], tau * (i + 0.5) / 4), 0.04, 0.07, ice))
    made.append(merge("DialStrike", mark))

    # Floor clock, 3.9 m across and 14 mm proud: a rug of metal inlay.
    floor = [lathe("Field", (0, 0, 0), F, [(0.02, 0.0), (1.90, 0.0), (1.90, 0.006), (0.02, 0.006)], lapis, 72)]
    for r, w, m in [(1.905, 0.040, brass), (1.285, 0.018, brass), (0.52, 0.022, rose)]:
        floor.append(lathe("Inlay", (0, 0, 0), F, [(r - w, 0.004), (r + w, 0.004), (r + w * .8, 0.012), (r - w * .8, 0.012)], m, 72))
    for i in range(60):
        a = tau * i / 60
        long = i % 5 == 0
        r0, r1, w = (1.78, 1.86, 0.030) if long else (1.81, 1.86, 0.014)
        floor.append(plate("Minute", turned(bar(0, r0, 0, r1, w), a), 0.005, 0.005, brass))
    for i in range(24):
        a = tau * i / 24
        tip = 1.20 if i % 6 == 0 else (0.98 if i % 2 == 0 else 0.76)
        half = 0.085 if i % 6 == 0 else 0.05
        rose_leaf = [(0, 0.55), (half, 0.55 + (tip - 0.55) * 0.3), (0, tip), (-half, 0.55 + (tip - 0.55) * 0.3)]
        floor.append(plate("Compass", turned(rose_leaf, a), 0.005, 0.004, brass if i % 2 == 0 else rose))
    for i, text in enumerate(ROMAN):
        x, y, a = at_hour(i, 1.53)
        floor += figure(text, 0.30, x, y, a, 0.005, 0.005, figures)
    made.append(merge("FloorDial", floor))
    arm = hand("FloorHand", 0.0, 1.27, 0.12, 0.014, 0.012, brass, rose, pearl, 0.80, 0.135)
    arm.append(cylinder("Hub", (0, 0, 0.022), F, 0.15, 0.022, brass, 32, False))
    arm.append(cylinder("Pin", (0, 0, 0.034), F, 0.065, 0.012, pearl, 24, False))
    made.append(merge("FloorHand", arm))

    total = 0
    for obj in made:
        assert not obj.data.validate()
        obj.data.calc_loop_triangles()
        n = len(obj.data.loop_triangles)
        pts = [v.co for v in obj.data.vertices]
        print("PART", obj.name, n, [round(max(abs(p[i]) for p in pts), 3) for i in range(3)])
        total += n
    print("TOTAL", total)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets/props/rebuild/orbital_strike_clock.glb"),
        export_format="GLB", export_texcoords=False, export_animations=False, export_cameras=False, export_lights=False)


if __name__ == "__main__":
    build()
