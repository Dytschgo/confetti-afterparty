"""Blender 5.3 Collection 07 playtest fixes.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
    --python-exit-code 1 --python scripts/blender/hero_collection07_fixes.py [-- stem ...]

Every number is a Godot metre (+Y up, -Z north). Each GLB is checked twice:
the authored vertices against an expected box before export, then the
exported accessor bounds against the same box after it is written.

  ocean_container           every freight box now has a solid underside
  ocean_liner               recessed hull vestibule, hull-hugging gangway,
                            piled landing pontoon; channel plane clearance
  foundry_lava_cliffs       stepped basalt shore and molten cascades
  orbital_carousel_terrace  crystalline asteroid island and carousel
  orbital_orrery_planets    banded, ringed binary armillary for the planter
  orbital_shuttle           Meridian shuttle showcase
  tidal_mezzanine_bridge    stairs seat flush in the north gallery openings
"""

from math import atan2, cos, floor, pi, sin, tau
from pathlib import Path
from random import Random
import json
import struct
import sys

import bpy
from mathutils import Vector, noise

SCRIPT = Path(__file__).resolve()
sys.dont_write_bytecode = True
sys.path.insert(0, str(SCRIPT.parent))
import hero_winter_ocean_neon_w2 as wo  # noqa: E402  (Model, palette, freight)

OUTPUT = SCRIPT.parents[2] / "assets" / "props" / "rebuild"
Model, finish, M, arc = wo.Model, wo.finish, wo.M, wo.arc
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
SIDES = (-1, 1)


def two_sided(mat):
    mat.use_backface_culling = False
    return mat


def n3(x, y, z):
    return noise.noise(Vector((x, y, z)))


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def lump(k, c, r, mat, seed=0.0, rough=0.18, freq=2.2, rows=8, count=14, squash=(1, 1, 1), smooth=True):
    """A noise-displaced sphere: leaf masses, fruit, boulders."""
    c = Vector(c)
    rings = []
    for j in range(1, rows):
        b = j * pi / rows
        ring = []
        for i in range(count):
            a = i * tau / count
            d = Vector((sin(b) * cos(a), cos(b), sin(b) * sin(a)))
            disp = 1 + rough * n3(d.x * freq + seed, d.y * freq + seed * 1.7, d.z * freq - seed)
            ring.append(c + Vector((d.x * squash[0], d.y * squash[1], d.z * squash[2])) * r * disp)
        rings.append(ring)
    k.loft(rings, mat, smooth)


def leaf(k, base, direction, normal, length, width, mat):
    """A leaf folded along its midrib (two triangles)."""
    side = direction.cross(normal).normalized()
    fold = normal * width * 0.22
    mid = base + direction * length * 0.42
    k.add([base, mid + side * width * 0.5 + fold, base + direction * length, mid - side * width * 0.5 + fold],
          [(0, 1, 2), (0, 2, 3)], mat)


def blossom(k, at, normal, size, petal, heart, seed):
    normal = normal.normalized()
    u = normal.cross(Y if abs(normal.y) < 0.9 else X).normalized()
    v = normal.cross(u)
    for p in range(5):
        a = p * tau / 5 + seed
        d = u * cos(a) + v * sin(a)
        k.oval(at + d * size * 0.55 + normal * size * 0.08, (size * 0.52, size * 0.09, size * 0.36),
               petal, 6, 4, 0.0, p, (d, normal, d.cross(normal)))
    k.oval(at + normal * size * 0.16, (size * 0.2, size * 0.16, size * 0.2), heart, 6, 4)


def verify(stem, expected):
    """Read the written GLB back and check every mesh's accessor bounds."""
    path = OUTPUT / (stem + ".glb")
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + size])
    report = []
    for node in gltf["nodes"]:
        if "mesh" not in node:
            continue
        lo, hi = [1e9] * 3, [-1e9] * 3
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            acc = gltf["accessors"][prim["attributes"]["POSITION"]]
            lo = [min(a, b) for a, b in zip(lo, acc["min"])]
            hi = [max(a, b) for a, b in zip(hi, acc["max"])]
        box_lo, box_hi = expected[node["name"]]
        if any(lo[i] < box_lo[i] - 1e-3 or hi[i] > box_hi[i] + 1e-3 for i in range(3)):
            raise ValueError(f"{stem}/{node['name']} bounds {lo} {hi} outside {box_lo} {box_hi}")
        report.append(f"{node['name']} min({lo[0]:.3f}, {lo[1]:.3f}, {lo[2]:.3f}) "
                      f"max({hi[0]:.3f}, {hi[1]:.3f}, {hi[2]:.3f})")
    if sorted(n["name"] for n in gltf["nodes"] if "mesh" in n) != sorted(expected):
        raise ValueError(f"{stem} variants differ from {sorted(expected)}")
    print(f"GLB {stem}.glb {len(data):,} bytes", flush=True)
    for line in report:
        print("    " + line, flush=True)


def model_bounds(model):
    pts = model.vertices
    return ([min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)])


def ship(stem, variants, expected):
    for name, model in variants.items():
        lo, hi = model_bounds(model)
        box_lo, box_hi = expected[name]
        if any(lo[i] < box_lo[i] - 1e-4 or hi[i] > box_hi[i] + 1e-4 for i in range(3)):
            raise ValueError(f"{stem}/{name} authored bounds {lo} {hi} outside {box_lo} {box_hi}")
    wo.export(stem, variants)
    verify(stem, expected)


LEAF_GLOSS = two_sided(finish("Glossy citrus leaf", "1F5D30", .04, .28))
STEM_GREEN = finish("Citrus stem", "3E6B2A", 0, .5)


# ------------------------------------------------------------ Ocean Terminal

def container_underside(k, dark):
    """A welded deck plate, cross members and fork pockets under every box."""
    k.box((0, 0.041, 0), (0.93, 0.022, 0.93), dark, 0.004)
    for i in range(11):
        z = (i - 5) * 0.084
        k.box((0, 0.017, z), (0.89, 0.027, 0.026), M["iron"], 0.004)
    for s in SIDES:
        k.box((0, 0.016, s * 0.2), (0.93, 0.03, 0.1), dark, 0.006)
        k.box((0, 0.0175, s * 0.2), (0.935, 0.018, 0.072), M["rubber"], 0.003)
    for end in SIDES:
        k.box((0, 0.02, end * 0.463), (0.92, 0.04, 0.05), dark, 0.006)


def freight_box(name, color, dark_color):
    k = wo.cargo_container(name, color, dark_color)
    container_underside(k, finish(name + " freight rails", dark_color, .36, .42))
    return k


def hull_half(x, y, stations, levels):
    w = stations[0][1] if x < stations[0][0] else stations[-1][1]
    for (x0, w0), (x1, w1) in zip(stations, stations[1:]):
        if x0 <= x <= x1:
            w = w0 + (w1 - w0) * (x - x0) / (x1 - x0)
            break
    r = levels[0][1] if y < levels[0][0] else levels[-1][1]
    for (y0, r0), (y1, r1) in zip(levels, levels[1:]):
        if y0 <= y <= y1:
            r = r0 + (r1 - r0) * (y - y0) / (y1 - y0)
            break
    return w * r


# The test plane (verify/focused/map_ocean.gd) sits 9.211 m from the
# liner's keel line on the +Z side. Keep 4.06 m of the 3.90 m margin.
LINER_Z_LIMIT = 5.15


def ocean_liner():
    k = Model()
    RED, ORANGE = wo.RED, wo.ORANGE
    hull = finish("Blue-black riveted hull", "172F4D", .36, .29)
    deck = finish("Oiled promenade teak", "AC7850", .08, .59)
    glass = finish("Blue bridge glazing", "335F7C", .3, .22, .14)
    sheer = finish("Golden sheer strake", "E4B561", .60, .31)
    ends = [(-18.05, .028), (-17.75, .62), (-17.1, 1.31), (-16.10, 2.16), (-14.63, 3.07),
            (-12.74, 3.79), (-10.42, 4.36), (-8.3, 4.61)]
    stations = ends + [(x * 1.02, 4.69 - .04 * cos(x * .16)) for x in range(-7, 14)]
    stations += [(14.22, 4.30), (15.42, 3.91), (16.57, 3.23), (17.53, 2.14), (17.94, 1.02), (18.02, .025)]
    levels = [(-.87, .67), (-.38, .76), (.67, .85), (1.07, .885), (3.19, .941),
              (4.42, .963), (5.95, .987), (6.28, .995), (6.44, .999),
              (7.17, 1.007), (7.41, 1.012), (7.63, 1.015)]
    finishes = [RED, RED, RED, hull, hull, hull, hull, sheer, hull, M["ivory"], M["ivory"]]
    DOOR_STATION = 8          # x -7.14 .. -6.12
    DOOR_BANDS = (4, 5)       # y 3.19 .. 5.95

    def skin(station, level, side):
        x, w = station
        y, ratio = level
        rise = max(0, (-x - 8) / 10) ** 2
        lift = max(0, y / 7.63)
        return Vector((x + rise * (1 - lift) * 2.05, y + rise * lift * 1.16, w * ratio * side))

    for s in SIDES:
        for i, (a, b) in enumerate(zip(stations, stations[1:])):
            for j, (y, upper) in enumerate(zip(levels, levels[1:])):
                corners = [skin(a, y, s), skin(b, y, s), skin(b, upper, s), skin(a, upper, s)]
                if s > 0 and i == DOOR_STATION and j in DOOR_BANDS:
                    continue  # the boarding vestibule is cut right into the shell
                if j == 4 and 7 < i < 28:
                    p, q, r, t = corners
                    mid = (p + q + r + t) / 4
                    border = [p, p.lerp(q, .5), q, q.lerp(r, .5), r, r.lerp(t, .5), t, t.lerp(p, .5)]
                    inside = [mid + (v - mid).normalized() * .231 for v in border]
                    socket = [v - Z * s * .17 for v in inside]
                    for n in range(8):
                        m = (n + 1) % 8
                        k.add([border[n], border[m], inside[m], inside[n]], [(0, 1, 2, 3)], hull)
                        k.add([inside[n], inside[m], socket[m], socket[n]], [(0, 1, 2, 3)], M["iron"])
                    k.disk(mid - Z * s * .134, .204, .035, M["amber"], Z, count=18)
                    k.ring(mid + Z * s * .020, .232, .038, sheer, Z, count=20)
                    k.ring(mid - Z * s * .064, .206, .014, M["iron"], Z, count=16)
                else:
                    k.add(corners, [(0, 1, 2, 3)], finishes[j])
            p, q = skin(a, levels[-1], s), skin(b, levels[-1], s)
            k.rod(p + Y * .49, q + Y * .49, .044, sheer)
            k.rod(p + Y * .24, q + Y * .24, .021, M["ivory"])
            for u in (0, .5):
                p0 = p.lerp(q, u)
                k.rod(p0, p0 + Y * .504, .029, M["ivory"], count=6)
    # A narrow plate closes the stem and the stern post between the two sides.
    for end, first, second in ((stations[0], -1, 1), (stations[-1], 1, -1)):
        for j, (y, upper) in enumerate(zip(levels, levels[1:])):
            k.add([skin(end, y, first), skin(end, y, second), skin(end, upper, second), skin(end, upper, first)],
                  [(0, 1, 2, 3)], finishes[j])
    for a, b in zip(stations, stations[1:]):
        k.add([skin(a, levels[-1], 1), skin(b, levels[-1], 1), skin(b, levels[-1], -1), skin(a, levels[-1], -1)],
              [(0, 1, 2, 3)], deck)
    for i in range(3):
        y = 7.65 + i * 1.48
        length, width = (26.4 - i * 4.4, 7.64 - i * 1.34)
        x = -i * .38
        k.box((x, y + .69, 0), (length, 1.42, width), M["ivory"], .76)
        k.box((x, y + 1.43, 0), (length + .31, .16, width + .27), M["ivory"], .79)
        k.box((x, y + 1.34, 0), (length + .25, .073, width + .22), sheer, .76)
        for s in SIDES:
            z = s * (width / 2 - .035)
            k.box((x, y + .79, z), (length - 1.55, .60, .123), glass, .096)
            for j in range(round(length / .88) - 1):
                off = (j / (round(length / .88) - 2) - .5) * (length - 1.52)
                k.box((x + off, y + .794, z + s * .079), (.106, .61, .044), M["ivory"], .013)
                if j % 4 == i:
                    k.box((x + off + .31, y + .79, z + s * .067), (.32, .52, .024), M["amber"], .014)
            k.rod((x - length * .45, y + 1.68, z), (x + length * .45, y + 1.68, z), .027, sheer)
    for x in [-3.34, 4.12]:
        bottom = Vector((x, 12.13, 0))
        upper = bottom + Vector((.52, 3.91, 0))
        dim = upper - bottom
        k.disk(bottom, 1.46, .36, M["iron"], count=44)
        k.rod(bottom, upper, 1.23, RED, 1.11, 44)
        k.rod(bottom + dim * .76, upper + dim * .048, 1.165, M["rubber"], 1.135, 44)
        k.rod(bottom + dim * .53, bottom + dim * .566, 1.19, M["ivory"], 1.183, 44)
        k.ring(upper + dim * .038, 1.126, .061, sheer, count=44)
        k.disk(upper + dim * .049, 1.06, .028, M["iron"], count=40)
    for s in SIDES:
        for x in [-7.30, -2.51, 2.36, 7.27]:
            boat = Vector((x, 8.35, s * 4.16))
            k.oval(boat, (1.70, .31, .463), ORANGE, 20, 8)
            k.oval(boat + Y * .25, (1.59, .104, .429), M["ivory"], 20, 8)
            for a in SIDES:
                davit = boat + X * a * 1.08 - Z * s * .62
                path = [davit - Y * .77, davit + Y * .43, davit + Y * .69 + Z * s * .28, davit + Y * .59 + Z * s * .61]
                k.tube(path, [.079, .067, .062, .059], M["ivory"], 10)
                k.rod(path[-1], boat + X * a * 1.08 + Y * .245, .017, M["iron"], count=6)
    anchor = Vector((-13.16, 3.23, 3.76))
    k.ring(anchor + Y * .67, .19, .048, sheer, Z, count=20)
    k.bar(anchor - Y * .46, anchor + Y * .56, .148, sheer)
    k.bar(anchor - X * .48 + Y * .24, anchor + X * .48 + Y * .24, .113, sheer)
    arc(k, anchor + Y * .03, X * .70, Y * .52, .105, sheer, pi, tau, 20)
    for s in SIDES:
        k.prism(anchor + X * .63 * s, [(0, 0), (.18 * s, .24), (.28 * s, -.082)], .15, sheer, bevel=.024)
    for x in (-12.70, 13.08):
        height = 7.77 if x < 0 else 7.63
        k.rod((x, height, 0), (x, height + 7.26, 0), .116, sheer, .061, 13)
        k.bar((x, height + 5.45, -1.55), (x, height + 5.45, 1.55), .107, M["ivory"])
        for s in SIDES:
            k.rod((x, height, s * 3.30), (x, height + 7.10, 0), .025, M["iron"], count=6)
    stairs, pontoon = Model(), Model()
    liner_boarding(k, stairs, pontoon, stations, levels, skin, hull, deck, sheer)
    zmax = max(p[2] for part in (k, stairs, pontoon) for p in part.vertices)
    if zmax > LINER_Z_LIMIT:
        raise ValueError(f"liner reaches z {zmax:.3f}, beyond the channel clearance limit")
    print(f"LINER channel clearance {9.2111 - zmax:.3f} m (needs > 3.90)", flush=True)
    return {"Liner": k, "Gangway": stairs, "Pontoon": pontoon}


def liner_boarding(k, stairs, pontoon, stations, levels, skin, hull, deck, sheer):
    """A recessed shell door, a glazed Art-Deco accommodation gangway down
    the hull, and a piled landing pontoon at the waterline beneath it. The
    stairs lift about their top step when she sails; the pontoon stays."""
    navy, iron, ivory, amber = M["navy"], M["iron"], M["ivory"], M["amber"]
    rubber, brass, gilt = M["rubber"], M["brass"], M["gilt"]
    a, b = stations[8], stations[9]
    lo, hi = levels[4], levels[6]
    p0, p1, p2, p3 = skin(a, lo, 1), skin(b, lo, 1), skin(b, hi, 1), skin(a, hi, 1)
    depth = 1.05
    # Vestibule: floor, ceiling, cheeks and back wall are solid slabs so the
    # recess reads from every angle. A warm lobby door glows at the back.
    x0, x1 = p0.x, p1.x
    y0, y1 = lo[0], hi[0]
    zf = max(p0.z, p1.z, p2.z, p3.z) + 0.03   # linings stand just proud of the shell
    zb = zf - depth
    k.box(((x0 + x1) / 2, y0 - 0.05, zf - depth / 2), (x1 - x0, 0.1, depth), deck, 0.0)
    k.box(((x0 + x1) / 2, y1 + 0.05, zf - depth / 2), (x1 - x0, 0.1, depth), ivory, 0.0)
    for x in (x0 + 0.04, x1 - 0.04):
        k.box((x, (y0 + y1) / 2, zf - depth / 2), (0.08, y1 - y0, depth), ivory, 0.0)
    k.box(((x0 + x1) / 2, (y0 + y1) / 2, zb), (x1 - x0, y1 - y0, 0.08), navy, 0.0)
    k.box(((x0 + x1) / 2, y0 + 1.0, zb + 0.05), (0.62, 1.86, 0.03), amber, 0.01)
    arc(k, Vector(((x0 + x1) / 2, y0 + 1.93, zb + 0.07)), X * 0.31, Y * 0.3, 0.03, gilt, 0, pi, 12)
    h = y1 - 0.25
    k.rod(((x0 + x1) / 2, h, zf - 0.5), ((x0 + x1) / 2, h - 0.22, zf - 0.5), 0.012, brass, count=6)
    k.oval(((x0 + x1) / 2, h - 0.3, zf - 0.5), (0.09, 0.11, 0.09), amber, 10, 6)
    # Stepped Deco architrave proud of the shell, round the cut edges.
    for step, (grow, depth_out, mat) in enumerate(((0.0, 0.06, sheer), (0.12, 0.035, ivory))):
        zz = zf + 0.02 + depth_out / 2
        k.box((x0 - grow - 0.05, (y0 + y1) / 2, zz), (0.1, y1 - y0 + 2 * grow + 0.1, depth_out), mat, 0.01)
        k.box((x1 + grow + 0.05, (y0 + y1) / 2, zz), (0.1, y1 - y0 + 2 * grow + 0.1, depth_out), mat, 0.01)
        k.box(((x0 + x1) / 2, y1 + grow + 0.05, zz), (x1 - x0 + 2 * grow + 0.2, 0.1, depth_out), mat, 0.01)
        k.box(((x0 + x1) / 2, y0 - grow - 0.05, zz), (x1 - x0 + 2 * grow + 0.2, 0.1, depth_out), mat, 0.01)
    hood = Vector(((x0 + x1) / 2, y1 + 0.32, zf + 0.2))
    for j in range(7):
        t = j / 6
        k.bar(hood + X * (t - 0.5) * 1.4, hood + X * (t - 0.5) * 1.1 + Y * 0.36 + Z * -0.18, 0.035, gilt)
    k.box(hood, (1.5, 0.06, 0.42), ivory, 0.02)

    # Accommodation gangway: hinged at the sill, landing on the pontoon.
    z_in, z_out = 4.50, 5.06
    width = z_out - z_in
    zc = (z_in + z_out) / 2
    top = Vector((x1 + 0.05, y0 - 0.01, zc))
    k.box(((x0 + x1) / 2 + 0.02, y0 - 0.06, zc - 0.02), (x1 - x0 + 0.3, 0.1, width + 0.1), iron, 0.02)
    k.box(((x0 + x1) / 2 + 0.02, y0 - 0.004, zc - 0.02), (x1 - x0 + 0.24, 0.012, width + 0.04), deck, 0.004)
    foot = Vector((1.95, 0.51, zc))
    print(f"GANGWAY hinge {tuple(top)} foot {tuple(foot)}", flush=True)
    k = stairs
    run = foot - top
    steps = 20
    for i in range(steps):
        t = (i + 0.5) / steps
        c = top.lerp(foot, t)
        k.box((c.x, c.y - 0.02, zc), (run.length / steps * 0.86, 0.04, width - 0.1), deck, 0.006)
        k.box((c.x + 0.16, c.y - 0.005, zc), (0.03, 0.03, width - 0.1), gilt, 0.004)
    for z in (z_in, z_out):
        k.bar(top + Vector((0, -0.12, z - zc)), foot + Vector((0, -0.12, z - zc)), 0.2, navy, 0.08)
        rail = [top.lerp(foot, j / 10) + Vector((0, 0.98, z - zc)) for j in range(11)]
        k.tube(rail, [0.025] * 11, sheer, 8)
        for j in range(11):
            p = top.lerp(foot, j / 10) + Z * (z - zc)
            k.rod(p, p + Y * 0.98, 0.018, brass, count=6)
    # Glazed canopy: ivory Deco ribs, gold ridge and clear panels.
    frames = 8
    for j in range(frames + 1):
        p = top.lerp(foot, j / frames)
        for z in (z_in, z_out):
            k.rod(Vector((p.x, p.y, z)), Vector((p.x, p.y + 2.05, z)), 0.03, ivory, count=8)
        ribs = [Vector((p.x, p.y + 2.05 + 0.18 * sin(pi * q / 8), z_in + width * q / 8)) for q in range(9)]
        k.tube(ribs, [0.026] * 9, ivory, 6)
        if j % 2 == 0:
            k.oval(Vector((p.x, p.y + 2.0, zc)), (0.07, 0.05, 0.07), amber, 10, 6)
    for j in range(frames):
        p, q = top.lerp(foot, j / frames), top.lerp(foot, (j + 1) / frames)
        k.add([Vector((p.x, p.y + 1.02, z_out)), Vector((q.x, q.y + 1.02, z_out)),
               Vector((q.x, q.y + 1.98, z_out)), Vector((p.x, p.y + 1.98, z_out))], [(0, 1, 2, 3)], M["glass"])
        for side_z in (z_in, z_out):
            k.add([Vector((p.x, p.y + 2.05, side_z)), Vector((q.x, q.y + 2.05, side_z)),
                   Vector((q.x, q.y + 2.17, zc)), Vector((p.x, p.y + 2.17, zc))], [(0, 1, 2, 3)], M["glass"])
    k.tube([top + Vector((0, 2.24, 0)), foot + Vector((0, 2.24, 0))], [0.03, 0.03], sheer, 8)
    # Hull knees carry the stringer; two davit hangers take the mid span.
    for t in (0.2, 0.5, 0.8):
        p = top.lerp(foot, t)
        shell = hull_half(p.x, p.y - 0.35, stations, levels)
        k.bar(Vector((p.x, p.y - 0.85, shell + 0.02)), Vector((p.x, p.y - 0.16, z_in)), 0.07, iron, 0.07)
        k.bar(Vector((p.x, p.y - 0.18, shell + 0.02)), Vector((p.x, p.y - 0.16, z_in)), 0.06, iron, 0.06)
        k.box(Vector((p.x, p.y - 0.85, shell + 0.03)), (0.2, 0.2, 0.06), sheer, 0.02)
    for t in (0.33, 0.66):
        p = top.lerp(foot, t)
        anchor = Vector((p.x, 6.2, hull_half(p.x, 6.2, stations, levels) + 0.06))
        k.box(anchor, (0.22, 0.16, 0.12), sheer, 0.02)
        k.rod(anchor, Vector((p.x, p.y + 2.2, z_in + 0.04)), 0.016, iron, count=6)

    # Landing pontoon (the dock apron) on four driven piles.
    k = pontoon
    px0, px1 = 1.25, 4.95
    # Laden she lies 0.3 m deeper, so the edge follows her hull higher up.
    pz0 = hull_half(3.0, 0.9, stations, levels) + 0.1
    pz1 = 5.12
    k.box(((px0 + px1) / 2, 0.05, (pz0 + pz1) / 2), (px1 - px0, 0.8, pz1 - pz0), navy, 0.05)
    k.box(((px0 + px1) / 2, 0.47, (pz0 + pz1) / 2), (px1 - px0 - 0.06, 0.05, pz1 - pz0 - 0.06), deck, 0.01)
    k.box(((px0 + px1) / 2, 0.43, pz1 - 0.02), (px1 - px0, 0.05, 0.04), sheer, 0.01)
    for j in range(9):
        x = px0 + 0.2 + j * (px1 - px0 - 0.4) / 8
        k.rod((x, 0.12, pz0 - 0.02), (x + 0.26, 0.12, pz0 - 0.02), 0.11, rubber, count=10)
    for x in (px0 + 0.3, px1 - 0.3):
        for z in (pz0 + 0.25, pz1 - 0.22):
            # The hull flares over the inner pair, which end at the deck.
            top = 1.62 if z > pz0 + 0.5 else 0.66
            k.rod((x, -2.2, z), (x, top, z), 0.1, iron, count=12)
            k.ring(Vector((x, 0.55, z)), 0.15, 0.03, sheer, count=14)
            k.turn(Vector((x, top, z)), [(0.12, 0), (0.12, 0.06), (0.05, 0.2), (0, 0.24)], M["bronze"], count=12)
            for h in (0.9, 1.3) if top > 1.0 else ():
                k.ring(Vector((x, h, z)), 0.104, 0.012, brass, count=12)
    for x in (2.7, 4.2):
        k.turn(Vector((x, 0.49, pz1 - 0.35)), [(0.08, 0), (0.07, 0.16), (0.1, 0.2), (0.1, 0.24), (0, 0.24)],
               iron, count=12)
    lamp = Vector((3.45, 0.49, pz1 - 0.2))
    k.rod(lamp, lamp + Y * 1.95, 0.04, iron, count=8)
    k.oval(lamp + Y * 2.08, (0.12, 0.15, 0.12), amber, 12, 7)
    k.turn(lamp + Y * 2.2, [(0.15, 0), (0.06, 0.1), (0, 0.16)], sheer, count=12)
    buoy = Vector((2.2, 1.15, pz1 - 0.06))
    k.rod(Vector((2.2, 0.49, pz1 - 0.06)), buoy + Y * 0.3, 0.025, iron, count=6)
    k.ring(buoy, 0.21, 0.055, wo.ORANGE, Z, count=18)
    # The gangway's roller foot rests on a hinged landing plate.
    k.box((foot.x + 0.2, 0.52, zc), (0.75, 0.03, width + 0.06), iron, 0.01)
    stairs.rod((foot.x - 0.08, 0.56, z_in), (foot.x - 0.08, 0.56, z_out), 0.05, rubber, count=10)


# ------------------------------------------------------------ Ember Foundry

SEA = -1.78
BASALT = [finish("Basalt strata ash", "433555", .05, .82), finish("Basalt strata violet", "5E4672", .05, .8),
          finish("Basalt strata deep", "2E2640", .05, .86), finish("Basalt strata plum", "6E4D6E", .05, .78)]
CRUST = finish("Cooled lava crust", "251C2C", .1, .7)
ASH_DUST = finish("Ash dusted ledge", "7C6585", 0, .9)
EMBER_SEAM = finish("Ember seam", "FF5E1A", 0, .4, 2.6)
MOLTEN = finish("Molten lava", "FF8A2A", 0, .32, 3.2)
MOLTEN_CORE = finish("White hot lava core", "FFD36A", 0, .3, 4.0)


def _site(i):
    z = -28.0 + 1.689 * i
    deck = smoothstep(7.0, 22.0, z) * 7.4
    x = 35.14 + 2.54 * sin(i * .426)
    peak = 3.21 + deck + 2.29 * sin(i * 1.75) + 1.184 * cos(3.24 * i)
    return x, peak, z


# Every flat seat matches harbour.gd: the funicular town block the cable
# car serves, and each hilltop palazzo (i % 3 == 0, z > 6) outside it. The
# seats sit 3 cm under each building's base so no two faces coincide.
TOWN = (35.40, 45.40, 16.80, 29.80, 11.15)
PALAZZO_SEATS = [(x + 3.42, peak + 1.862 - 0.03, z) for x, peak, z in (_site(i) for i in range(0, 33, 3))
                 if 6 < z < TOWN[2]]
CASCADES = [(-10.0, 7.727), (5.0, 5.384)]


def _profile(u, peak):
    keys = [(-4.6, SEA - 1.4), (-2.7, SEA - 0.35), (-2.0, 0.22 * peak), (-1.1, 0.74 * peak), (0.1, peak),
            (1.9, peak + 0.45), (3.0, peak + 1.6), (5.6, peak + 1.93), (7.4, peak + 0.4), (9.5, SEA - 0.6)]
    if u <= keys[0][0]:
        return keys[0][1]
    for (u0, h0), (u1, h1) in zip(keys, keys[1:]):
        if u <= u1:
            t = (u - u0) / (u1 - u0)
            t = t * t * (3 - 2 * t)
            return h0 + (h1 - h0) * t
    return keys[-1][1]


def _shore_axis(z):
    return 35.14 + 2.54 * sin((z + 28.0) / 1.689 * .426)


def _cliff_height(x, z):
    i = (z + 28.0) / 1.689
    ax = _shore_axis(z)
    peak = 3.4 + smoothstep(7.0, 22.0, z) * 7.4 + 1.1 * sin(i * 0.61 + 0.8) + 0.55 * sin(i * 1.75)
    h = _profile(x - ax, max(peak, 2.6))
    h += 0.7 * n3(x * 0.22, z * 0.22, 0.7) + 0.18 * n3(x * 1.1, z * 1.1, 4.1)
    if h > SEA:
        # Stepped basalt strata: flat benches broken by near-vertical risers.
        step = 0.92
        band, frac = divmod(h / step, 1.0)
        terraced = (band + smoothstep(0.62, 0.95, frac)) * step
        h = terraced * 0.9 + h * 0.1
    for cz, lip in CASCADES:
        gully = 0.55 * smoothstep(1.2, 0.0, abs(z - cz)) * smoothstep(36.5, 34.0, x)
        h -= gully
    for px, py, pz in PALAZZO_SEATS:
        w = smoothstep(3.9, 2.55, max(abs(x - px), abs(z - pz)))
        h = h * (1 - w) + py * w
    x0, x1, z0, z1, top = TOWN
    d = max(x0 - x, x - x1, z0 - z, z - z1)
    w = smoothstep(1.4, 0.0, d)
    h = h * (1 - w) + top * w
    return h


def lava_cliffs():
    rock, lava = Model(), Model()
    xs = [29.7 + 0.42 * j for j in range(39)]
    zs = [-30.6 + 0.42 * j for j in range(146)]
    rng = Random(7341)
    grid = []
    for z in zs:
        row = []
        for x in xs:
            jx, jz = rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12)
            if x == xs[0]:
                jx = 0.0
            px, pz = x + jx, z + jz
            row.append(Vector((px, _cliff_height(px, pz), pz)))
        grid.append(row)
    for r in range(len(zs) - 1):
        for c in range(len(xs) - 1):
            a, b, cc, d = grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]
            for tri in ((a, b, cc), (a, cc, d)):
                normal = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
                mid = (tri[0].y + tri[1].y + tri[2].y) / 3
                band = int(floor(mid / 0.92))
                if abs(normal.y) > 0.86 and mid > SEA + 0.3:
                    mat = ASH_DUST if band % 3 else CRUST
                else:
                    mat = BASALT[band % 4]
                rock.add(list(tri), [(0, 1, 2)], mat)
    # Columnar basalt organ pipes at the toe and on the lower terraces.
    for n in range(24):
        z = -28.0 + n * 2.4 + rng.uniform(-0.5, 0.5)
        if any(abs(z - cz) < 1.6 for cz, _ in CASCADES):
            continue
        base_x = _shore_axis(z) - rng.uniform(1.7, 2.3)
        for col in range(rng.randint(4, 7)):
            cx = base_x + rng.uniform(-0.45, 0.45)
            cz = z + rng.uniform(-0.6, 0.6)
            if cx < 30.2:
                continue
            g = max(SEA - 0.3, _cliff_height(cx, cz))
            h = rng.uniform(0.35, 1.25)
            r = rng.uniform(0.24, 0.36)
            tilt = rng.uniform(-0.09, 0.09)
            rock.turn(Vector((cx, g - 0.35, cz)), [(r, 0), (r, h), (r * 0.9, h + 0.06), (0, h + 0.06)],
                      BASALT[(n + col) % 4], count=6,
                      modulation=lambda a, row, rr, hh, t=tilt: (rr, hh + (t * cos(a) * 3 * rr if row >= 1 else 0)))
    # Boulders and spatter cones along the waterline.
    for n in range(60):
        z = -29.5 + n * 0.99 + rng.uniform(-0.3, 0.3)
        i = (z + 28.0) / 1.689
        x = 35.14 + 2.54 * sin(i * .426) - rng.uniform(2.6, 3.4)
        if x < 30.3:
            x = 30.3 + rng.uniform(0, 0.3)
        lump(rock, (x, SEA + rng.uniform(-0.1, 0.15), z), rng.uniform(0.28, 0.6), BASALT[n % 4], n * 1.3,
             0.32, 1.7, 6, 9, (1.2, 0.62, 1.0), smooth=False)

    # Molten cascades braid down each gully into steaming pools at the sea.
    for cz, lip in CASCADES:
        for braid in range(4):
            wob = braid * 1.9
            pts = []
            x = 36.3 - 0.15 * braid
            while x > 30.0:
                z = cz + (braid - 1.5) * 0.34 + 0.22 * sin(x * 1.7 + wob)
                h = _cliff_height(x, z)
                if h < SEA:
                    pts.append(Vector((x, SEA + 0.02, z)))
                    break
                pts.append(Vector((x, h + 0.07, z)))
                x -= 0.16
            radius = [0.17 + 0.05 * sin(j * 0.7 + wob) - 0.03 * braid / 3 for j in range(len(pts))]
            lava.tube(pts, radius, MOLTEN, 8)
            if braid in (1, 2):
                lava.tube([q + Y * 0.08 for q in pts], [r * 0.45 for r in radius], MOLTEN_CORE, 6)
        vent = Vector((36.5, _cliff_height(36.5, cz) + 0.04, cz))
        lava.turn(vent, [(0.0, 0.0), (0.85, 0.0), (0.92, -0.06)], MOLTEN_CORE, count=24,
                  modulation=lambda a, row, r, h: (r * (1 + 0.18 * sin(a * 5)), h))
        shore = 36.5
        while _cliff_height(shore, cz) > SEA and shore > 31.0:
            shore -= 0.05
        pool = Vector((max(shore - 0.45, 31.05), SEA + 0.025, cz))
        print(f"CASCADE z {cz}: vent ({vent.x:.2f}, {vent.y:.2f}), shore x {shore:.2f}, pool x {pool.x:.2f}",
              flush=True)
        lava.turn(pool, [(0.0, 0.0), (1.0, 0.0), (1.1, -0.02)], MOLTEN, count=28,
                  modulation=lambda a, row, r, h: (r * (1 + 0.22 * sin(a * 4 + cz)), h))
    # Ember seams glow along the ledges either side of each cascade.
    for cz, lip in CASCADES:
        for side in SIDES:
            for level in range(3):
                pts = []
                for j in range(12):
                    z = cz + side * (1.4 + j * 0.28)
                    x = _shore_axis(z) - 0.9 + level * 1.1 + 0.2 * sin(j)
                    h = _cliff_height(x, z)
                    if h < SEA + 0.4:
                        break
                    pts.append(Vector((x, h + 0.03, z)))
                if len(pts) > 2:
                    lava.tube(pts, [0.045 * (1 - abs(j - 5.5) / 7) + 0.01 for j in range(len(pts))], EMBER_SEAM, 5)
    return rock, lava


# ------------------------------------------------------------ Orbital Pavilion

ROCK_ASTEROID = [finish("Asteroid violet basalt", "4D3B6B", .08, .78), finish("Asteroid dusk stone", "3A2D55", .08, .8),
                 finish("Asteroid lilac strata", "6B5590", .1, .72), finish("Asteroid deep shadow", "261D3C", .05, .86)]
CRYSTAL_WARM = finish("Warm glowing crystal", "FFB45E", .2, .12, 1.6)
CRYSTAL_ROSE = finish("Rose glowing crystal", "FF6FCB", .2, .12, 1.5)
CRYSTAL_ICE = finish("Ice glowing crystal", "6DE7FF", .2, .12, 1.4)
MOSS = finish("Star moss meadow", "3E6A5C", 0, .8)
PAVING = finish("Pearl terrace paving", "E6E1EA", .05, .45)
PETAL_PINK = two_sided(finish("Blossom pink", "FF8FD0", 0, .45, .12))
PETAL_WHITE = two_sided(finish("Blossom white", "FFF2FA", 0, .45, .08))
PETAL_VIOLET = two_sided(finish("Blossom violet", "B98CFF", 0, .45, .12))
CAROUSEL_RED = finish("Carousel crimson", "C8304A", .1, .4)
CAROUSEL_CREAM = finish("Carousel cream", "FFF1DC", .05, .4)
HORSE_COATS = [finish("Horse pearl", "F7F1EA", .05, .35), finish("Horse lilac", "CDB6F2", .05, .35),
               finish("Horse rose", "F7BFD5", .05, .35), finish("Horse sky", "BFE3F7", .05, .35)]
MANE = finish("Gilded mane", "F2C46A", .7, .28)
BULB = finish("Carousel bulb", "FFE7A8", 0, .3, 2.2)


def carousel_terrace():
    k = Model()
    rng = Random(2025)
    R = 5.4
    # Terrace deck: pearl paving ring, star-moss garden, gilt nosing.
    k.turn(Vector((0, 0, 0)), [(0.0, 0.0), (R - 0.05, 0.0), (R, -0.06), (R, -0.24)], PAVING, count=64)
    k.turn(Vector((0, 0.004, 0)), [(3.25, 0.0), (R - 0.35, 0.0)], MOSS, count=64)
    k.ring(Vector((0, -0.08, 0)), R + 0.02, 0.06, M["gilt"], count=72)
    k.ring(Vector((0, -0.2, 0)), R + 0.01, 0.04, M["brass"], count=72)
    # Craggy crystalline underside, built as stepped strata.
    rows = [(R, -0.24), (R - 0.05, -0.6), (R - 0.45, -1.1), (R - 1.0, -1.65), (R - 1.55, -2.2), (R - 2.15, -2.75),
            (R - 2.7, -3.3), (R - 3.3, -3.85), (R - 3.95, -4.4), (R - 4.6, -4.85), (0.18, -5.1)]
    count = 44
    rings = []
    for row, (r, h) in enumerate(rows):
        ring = []
        for i in range(count):
            a = i * tau / count
            grow = min(1.0, row / 3)
            jag = 1 + grow * (0.16 * n3(cos(a) * 2.1, h * 0.7, sin(a) * 2.1)
                              + 0.07 * n3(cos(a) * 6, h * 2, sin(a) * 6))
            hh = h + (0.0 if row == 0 else 0.22 * n3(cos(a) * 3, h, sin(a) * 3 + 5))
            ring.append(Vector((r * jag * cos(a), hh, r * jag * sin(a))))
        rings.append(ring)
    for row in range(len(rings) - 1):
        for i in range(count):
            j = (i + 1) % count
            mat = ROCK_ASTEROID[(row + (i // 5) % 2) % 4]
            k.add([rings[row][i], rings[row][j], rings[row + 1][j], rings[row + 1][i]], [(0, 1, 2, 3)], mat)
    k.add(list(reversed(rings[-1])), [tuple(range(count))], ROCK_ASTEROID[3])
    # Overhanging ledges, then glowing crystal geodes erupting below.
    for n in range(14):
        a = n * tau / 14 + rng.uniform(-0.1, 0.1)
        row = rng.randint(2, 7)
        r, h = rows[row]
        p = Vector((cos(a) * r * 1.02, h + 0.1, sin(a) * r * 1.02))
        lump(k, p, rng.uniform(0.45, 0.75), ROCK_ASTEROID[n % 4], n * 2.3, 0.3, 1.8, 6, 9, (1.3, 0.5, 1.0), False)
    crystals = [CRYSTAL_WARM, CRYSTAL_ROSE, CRYSTAL_WARM, CRYSTAL_ICE]
    for n in range(26):
        a = n * 2.399
        row = rng.randint(3, 9)
        r, h = rows[row]
        out = Vector((cos(a), -0.6 - 0.1 * row, sin(a))).normalized()
        root = Vector((cos(a) * r * 0.9, h, sin(a) * r * 0.9))
        for c in range(rng.randint(3, 5)):
            d = (out + Vector((rng.uniform(-.45, .45), rng.uniform(-.3, .2), rng.uniform(-.45, .45)))).normalized()
            length = rng.uniform(0.35, 0.95)
            width = length * rng.uniform(0.14, 0.2)
            k.turn(root + d * 0.05, [(width * 0.6, -0.1), (width, 0.0), (width, length * 0.72), (0, length)],
                   crystals[(n + c) % 4], d, count=6)
    k.turn(Vector((0, -5.1, 0)), [(0.32, 0.2), (0.26, -0.1), (0.0, -0.55)], CRYSTAL_WARM, Y, 6)
    # Trailing roots and wisteria under the rim.
    for n in range(18):
        a = n * tau / 18 + 0.11
        start = Vector((cos(a) * (R - 0.08), -0.3, sin(a) * (R - 0.08)))
        drop = rng.uniform(0.8, 1.7)
        path = [start + Vector((cos(a) * 0.05 * j, -drop * j / 5, sin(a) * 0.05 * j))
                + Vector((0.05 * sin(j + n), 0, 0.05 * cos(j * 1.3 + n))) for j in range(6)]
        k.tube(path, [0.04, 0.035, 0.03, 0.022, 0.016, 0.01], M["bronze"] if n % 3 else MOSS, 6)
        for j in range(1, 6):
            blossom(k, path[j] + Vector((cos(a), 0, sin(a))) * 0.05, Vector((cos(a), -0.4, sin(a))), 0.06,
                    PETAL_VIOLET if (j + n) % 2 else PETAL_PINK, M["gilt"], j)
    # Gilt balustrade, lantern newels and a ring of blossom beds.
    posts = 36
    for i in range(posts):
        a = i * tau / posts
        p = Vector((cos(a) * (R - 0.14), 0, sin(a) * (R - 0.14)))
        k.turn(p, [(0.06, 0), (0.06, 0.08), (0.035, 0.14), (0.03, 0.82), (0.05, 0.86), (0.05, 0.92), (0, 0.94)],
               M["brass"], count=10)
        if i % 4 == 0:
            k.oval(p + Y * 1.05, (0.09, 0.1, 0.09), BULB, 10, 6)
            k.turn(p + Y * 0.94, [(0.05, 0), (0.07, 0.03), (0, 0.05)], M["gilt"], count=10)
        q = Vector((cos(a + tau / posts) * (R - 0.14), 0, sin(a + tau / posts) * (R - 0.14)))
        arc(k, (p + q) / 2 + Y * 0.42, (q - p) / 2, Y * 0.3, 0.012, M["gilt"], 0, pi, 8)
    k.tube([Vector((cos(i * tau / 72) * (R - 0.14), 0.9, sin(i * tau / 72) * (R - 0.14))) for i in range(72)],
           [0.03] * 72, M["gilt"], 8, loop=True)
    k.tube([Vector((cos(i * tau / 72) * (R - 0.14), 0.18, sin(i * tau / 72) * (R - 0.14))) for i in range(72)],
           [0.022] * 72, M["brass"], 6, loop=True)
    petals = [PETAL_PINK, PETAL_WHITE, PETAL_VIOLET]
    for n in range(120):
        a = rng.uniform(0, tau)
        r = rng.uniform(3.45, R - 0.45)
        if 0.55 < (a % tau) < 1.45 and r > 3.6:
            continue  # the observatory kiosk stands here
        p = Vector((cos(a) * r, 0.0, sin(a) * r))
        stalk = rng.uniform(0.18, 0.42)
        k.rod(p, p + Y * stalk, 0.012, STEM_GREEN, count=5)
        for leaf_n in range(2):
            d = Vector((cos(a + leaf_n * 2.6 + n), 0.5, sin(a + leaf_n * 2.6 + n))).normalized()
            leaf(k, p + Y * stalk * 0.3, d, Vector((0, 1, 0)).cross(d).cross(d).normalized() * -1, 0.14, 0.05,
                 LEAF_GLOSS)
        blossom(k, p + Y * stalk, Vector((rng.uniform(-.3, .3), 1, rng.uniform(-.3, .3))), rng.uniform(0.06, 0.09),
                petals[n % 3], M["gilt"], n)
    # Observatory kiosk with a copper dome, between carousel and rail.
    a = 1.0
    kiosk = Vector((cos(a) * 4.35, 0, sin(a) * 4.35))
    k.turn(kiosk, [(0.62, 0), (0.62, 1.55), (0.68, 1.6), (0.68, 1.7), (0, 1.7)], CAROUSEL_CREAM, count=24)
    k.turn(kiosk + Y * 1.7, [(0.64, 0), (0.6, 0.25), (0.45, 0.5), (0.22, 0.66), (0, 0.7)], M["bronze"], count=24)
    k.rod(kiosk + Y * 2.4, kiosk + Y * 2.72, 0.02, M["gilt"], count=6)
    wo.star(k, kiosk + Y * 2.8, 0.1, M["gilt"])
    for w in range(5):
        b = a + pi + (w - 2) * 0.55
        d = Vector((cos(b), 0, sin(b)))
        k.box(kiosk + d * 0.61 + Y * 0.95, (0.3, 0.04, 0.5), M["amber"], 0.01, d.cross(Y), Y)
        arc(k, kiosk + d * 0.63 + Y * 1.2, d.cross(Y) * 0.16, Y * 0.14, 0.018, M["gilt"], 0, pi, 8)
    k.rod(kiosk + Y * 2.05 + Vector((-cos(a), 0, -sin(a))) * 0.3, kiosk + Y * 2.4 + Vector((-cos(a), 0.5, -sin(a))) * 0.7,
          0.07, M["brass"], 0.05, 12)
    # Blossom tree beyond the canopy eave.
    a = 3.9
    base = Vector((cos(a) * 4.55, 0, sin(a) * 4.55))
    trunk = [base, base + Vector((0.1, 1.2, 0.05)), base + Vector((-0.1, 2.6, 0.12)), base + Vector((0.05, 3.9, 0))]
    k.tube(trunk, [0.16, 0.12, 0.09, 0.06], M["bronze"], 9)
    crown = base + Vector((0, 5.0, 0))
    for n in range(9):
        b = n * 2.399
        c = crown + Vector((cos(b) * 0.6, rng.uniform(-0.35, 0.45), sin(b) * 0.6))
        k.tube([trunk[-1], trunk[-1].lerp(c, 0.5) + Y * 0.2, c], [0.06, 0.04, 0.02], M["bronze"], 6)
        lump(k, c, rng.uniform(0.42, 0.6), PETAL_PINK if n % 3 else PETAL_WHITE, n * 1.9, 0.22, 2.6, 7, 12)
    terrace = k

    ride = Model()
    ride.turn(Vector((0, 0.018, 0)), [(0.0, 0.0), (3.0, 0.0), (3.05, 0.04), (3.05, 0.24), (2.98, 0.28), (0, 0.28)],
              M["bronze"], count=48)
    ride.ring(Vector((0, 0.16, 0)), 3.06, 0.035, M["gilt"], count=64)
    for i in range(24):
        a = i * tau / 24
        ride.oval(Vector((cos(a) * 3.07, 0.16, sin(a) * 3.07)), (0.03, 0.03, 0.03), BULB, 6, 4)
    ride.turn(Vector((0, 0.28, 0)), [(0.62, 0), (0.55, 0.2), (0.55, 2.8), (0.65, 2.95), (0, 2.95)], M["teal"], count=16)
    for i in range(8):
        a = (i + 0.5) * tau / 8
        d = Vector((cos(a), 0, sin(a)))
        ride.box(d * 0.56 + Y * 1.6, (0.34, 0.02, 1.9), M["silver"], 0.005, d.cross(Y), Y)
        ride.box(d * 0.555 + Y * 1.6, (0.4, 0.015, 1.98), M["gilt"], 0.005, d.cross(Y), Y)
    # Striped canopy: 16 gores, a sagging cone up to the cupola.
    gores = 16
    eave, apex = 3.42, 5.55
    prev = None
    for i in range(gores + 1):
        a = i * tau / gores
        line = []
        for j in range(7):
            t = j / 6
            r = 3.5 * (1 - t) + 0.32 * t
            h = eave + (apex - eave) * (t ** 0.8) - 0.18 * sin(pi * t)
            line.append(Vector((cos(a) * r, h, sin(a) * r)))
        if prev is not None:
            for j in range(6):
                ride.add([prev[j], line[j], line[j + 1], prev[j + 1]], [(0, 1, 2, 3)],
                         CAROUSEL_RED if i % 2 else CAROUSEL_CREAM, True)
                ride.add([prev[j + 1], line[j + 1], line[j], prev[j]], [(0, 1, 2, 3)], M["navy"], True)
            mid = (prev[0] + line[0]) / 2
            out = Vector((mid.x, 0, mid.z)).normalized()
            ride.oval(mid - Y * 0.2 + out * 0.04, (0.48, 0.26, 0.05), CAROUSEL_RED if i % 2 else CAROUSEL_CREAM,
                      10, 5, 0.0, i, (out.cross(Y).normalized(), Y, out))
            ride.oval(mid - Y * 0.06 + out * 0.06, (0.08, 0.08, 0.04), BULB, 8, 5)
        prev = line
    for i in range(gores):
        a = i * tau / gores
        ride.tube([Vector((cos(a) * 3.5, eave, sin(a) * 3.5)), Vector((cos(a) * 0.32, apex, sin(a) * 0.32))],
                  [0.025, 0.02], M["gilt"], 6)
    ride.ring(Vector((0, eave, 0)), 3.5, 0.05, M["gilt"], count=64)
    ride.turn(Vector((0, eave - 0.32, 0)), [(3.46, 0), (3.5, 0.02), (3.5, 0.3), (3.46, 0.32)], M["navy"], count=48)
    for i in range(32):
        a = i * tau / 32
        ride.oval(Vector((cos(a) * 3.515, eave - 0.16, sin(a) * 3.515)), (0.035, 0.035, 0.035), BULB, 6, 4)
    ride.turn(Vector((0, apex - 0.1, 0)), [(0.42, 0), (0.42, 0.4), (0.48, 0.45), (0.3, 0.8), (0.0, 0.95)],
              M["gilt"], count=16)
    ride.rod(Vector((0, apex + 0.85, 0)), Vector((0, apex + 1.12, 0)), 0.025, M["gilt"], count=6)
    wo.star(ride, Vector((0, apex + 1.22, 0)), 0.13, M["gilt"], X, Y, 0.03)
    # Eight sculpted horses on twisted brass poles.
    for i in range(8):
        a = i * tau / 8
        lift = 0.95 if i % 2 else 1.22
        _horse(ride, a, 2.42, lift, HORSE_COATS[i % 4])
    return terrace, ride


def _horse(k, angle, radius, lift, coat):
    d = Vector((cos(angle), 0, sin(angle)))
    fwd = d.cross(Y).normalized()
    c = d * radius + Y * lift
    # Twisted brass pole through the saddle.
    pole = [d * radius + Y * (0.28 + 3.1 * t / 12) + (fwd * cos(t * 1.4) + d * sin(t * 1.4)) * 0.012
            for t in range(13)]
    k.tube(pole, [0.026] * 13, M["brass"], 6)
    k.oval(c, (0.15, 0.17, 0.36), coat, 14, 8, 0.0, 0, (d, Y, fwd))
    k.oval(c + fwd * 0.3 + Y * 0.05, (0.14, 0.16, 0.14), coat, 12, 7, 0.0, 0, (d, Y, fwd))
    neck = [c + fwd * 0.3 + Y * 0.08, c + fwd * 0.4 + Y * 0.28, c + fwd * 0.44 + Y * 0.42]
    k.tube(neck, [0.1, 0.085, 0.07], coat, 10)
    head = c + fwd * 0.55 + Y * 0.44
    k.oval(head, (0.075, 0.08, 0.16), coat, 10, 6, 0.0, 0, (d, (Y - fwd * 0.4).normalized(), (fwd + Y * 0.4).normalized()))
    k.oval(head + fwd * 0.12 - Y * 0.04, (0.06, 0.06, 0.06), coat, 8, 5)
    for s in SIDES:
        k.rod(head - fwd * 0.06 + Y * 0.07 + d * s * 0.04, head - fwd * 0.08 + Y * 0.17 + d * s * 0.045, 0.02,
              coat, 0.004, 6)
    mane = [c + fwd * 0.28 + Y * 0.2, c + fwd * 0.36 + Y * 0.36, head - fwd * 0.08 + Y * 0.1]
    k.tube(mane, [0.05, 0.055, 0.03], MANE, 7)
    tail = [c - fwd * 0.34 + Y * 0.06, c - fwd * 0.46 - Y * 0.02, c - fwd * 0.52 - Y * 0.24, c - fwd * 0.46 - Y * 0.4]
    k.tube(tail, [0.04, 0.05, 0.04, 0.015], MANE, 7)
    k.oval(c + Y * 0.15, (0.165, 0.04, 0.2), CAROUSEL_RED, 12, 5)
    k.ring(c + Y * 0.12, 0.17, 0.012, M["gilt"], Y, count=16)
    for s in SIDES:
        hip = c - fwd * 0.22 + d * s * 0.08 - Y * 0.06
        k.tube([hip, hip - Y * 0.22 - fwd * 0.08, hip - Y * 0.44 - fwd * 0.02], [0.05, 0.035, 0.028], coat, 7)
        k.oval(hip - Y * 0.47 - fwd * 0.02, (0.035, 0.03, 0.045), M["gilt"], 6, 4)
        chest = c + fwd * 0.26 + d * s * 0.07 - Y * 0.06
        knee = chest + fwd * 0.18 - Y * 0.14
        k.tube([chest, knee, knee - Y * 0.14 - fwd * 0.08], [0.048, 0.034, 0.026], coat, 7)
        k.oval(knee - Y * 0.16 - fwd * 0.09, (0.033, 0.03, 0.042), M["gilt"], 6, 4)


ORRERY_AMBER = [finish("Gas giant amber", "F2A04E", .15, .4, .25), finish("Gas giant cream", "FFE3B5", .1, .4, .2),
                finish("Gas giant rust", "C2582E", .15, .45, .2), finish("Gas giant gold", "E8C06A", .2, .38, .22)]
ORRERY_ICE = [finish("Ice world blue", "5FB8F0", .15, .3, .3), finish("Ice world frost", "E2F6FF", .1, .3, .25),
              finish("Ice world teal", "3A8FB8", .15, .3, .25)]
ORRERY_RING = two_sided(finish("Planet ring dust", "F7DDB0", .3, .35, .2, .85))
ICE_RING = two_sided(finish("Ice ring dust", "B8E6FF", .3, .3, .3, .8))
MOON = finish("Cratered moon", "C9C3D6", .05, .7)


def banded(k, center, radius, mats, axis, bands, seed):
    center = Vector(center)
    u = axis.cross(Z).normalized() if abs(axis.dot(Z)) < .95 else X
    v = axis.cross(u)
    for b in range(bands):
        lo, hi = pi * b / bands, pi * (b + 1) / bands
        rings = []
        for row in range(4):
            phi = lo + (hi - lo) * row / 3
            ring = []
            for i in range(28):
                a = i * tau / 28
                wav = 0.012 * sin(a * 3 + b * 1.7 + seed)
                p = (u * cos(a) + v * sin(a)) * sin(phi + wav) + axis * cos(phi + wav)
                ring.append(center + p * radius)
            rings.append(ring)
        k.loft(rings, mats[b % len(mats)], True, caps=False)


def flat_ring(k, center, inner, outer, mat, axis, count=48, thick=0.004):
    k.turn(center, [(inner, -thick), (outer, -thick), (outer, thick), (inner, thick)], mat, axis, count, True)


def orrery_planets():
    k = Model()
    gilt, brass, bronze = M["gilt"], M["brass"], M["bronze"]
    # Gilt sun boss at the hub.
    k.oval((0, 0, 0), (0.1, 0.1, 0.1), finish("Armillary sun", "FFC96A", .2, .3, 1.6), 14, 8)
    for i in range(12):
        a = i * tau / 12
        d = Vector((cos(a), sin(a) * 0.0, sin(a)))
        k.rod(d * 0.1, d * (0.17 if i % 2 else 0.2), 0.012, gilt, 0.002, 5)
    # Amber gas giant: banded, storm spot, tilted rings and two moons.
    amber = Vector((-0.68, 0.21, 0))
    tilt = Vector((0.2, 1, 0.25)).normalized()
    banded(k, amber, 0.283, ORRERY_AMBER, tilt, 9, 0.4)
    spot_dir = tilt.cross(Z).normalized()
    k.oval(amber + spot_dir * 0.27 - tilt * 0.06, (0.012, 0.045, 0.03), ORRERY_AMBER[2], 10, 6, 0.0, 0,
           (spot_dir, tilt, spot_dir.cross(tilt)))
    flat_ring(k, amber, 0.36, 0.46, ORRERY_RING, tilt, 56)
    flat_ring(k, amber, 0.47, 0.5, ORRERY_RING, tilt, 56, 0.003)
    k.ring(amber, 0.505, 0.006, gilt, tilt, 56)
    for m_i, (r, a, size) in enumerate(((0.62, 0.9, 0.05), (0.56, 3.6, 0.038))):
        pos = amber + Vector((cos(a) * r * 0.75, 0.12 * (1 if m_i else -1), sin(a) * r))
        lump(k, pos, size, MOON, m_i * 3.0, 0.12, 4.0, 6, 10)
        k.rod(amber, pos, 0.006, brass, count=5)
    # Ice world: frost bands and a slender ring.
    ice = Vector((0.68, -0.21, 0))
    tilt2 = Vector((-0.35, 1, 0.1)).normalized()
    banded(k, ice, 0.197, ORRERY_ICE, tilt2, 7, 1.3)
    flat_ring(k, ice, 0.25, 0.33, ICE_RING, tilt2, 48)
    k.ring(ice, 0.335, 0.005, gilt, tilt2, 48)
    moon = ice + Vector((0.12, 0.22, 0.3))
    lump(k, moon, 0.04, MOON, 7.0, 0.12, 4.0, 6, 10)
    k.rod(ice, moon, 0.006, brass, count=5)
    # Arms from the hub to both worlds, with turned collars.
    for p in (amber, ice):
        k.rod(Vector((0, 0, 0)), p * 0.55, 0.02, brass, 0.016, 8)
        k.turn(p * 0.55, [(0.03, -0.02), (0.035, 0), (0.03, 0.02)], gilt, p.normalized(), 10)
        k.rod(p * 0.55, p * 0.9, 0.013, brass, 0.01, 8)
    # Engraved armillary: two rings at the old tilts, a meridian and an
    # equatorial zodiac band, with ticks, glyph medallions and spokes.
    a1 = Vector((sin(0.33), cos(0.33), 0))       # Basis(BACK, -0.33) * UP
    a2 = Vector((0, cos(0.56), sin(0.56)))      # Basis(RIGHT, 0.56) * UP
    for radius, wire, axis, ticks in ((1.21, 0.024, a1, 72), (1.31, 0.017, a2, 36)):
        u = axis.cross(Z if abs(axis.dot(Z)) < .95 else X).normalized()
        v = axis.cross(u)
        flat_ring(k, Vector(), radius - 0.03, radius + 0.03, brass, axis, 96, 0.009)
        k.ring(Vector(), radius + 0.03, wire * 0.5, gilt, axis, 96)
        k.ring(Vector(), radius - 0.03, wire * 0.4, gilt, axis, 96)
        for t in range(ticks):
            a = t * tau / ticks
            d = u * cos(a) + v * sin(a)
            long = t % (ticks // 12) == 0
            k.box(d * radius + axis * 0.011, (0.008, 0.004, 0.05 if long else 0.025), bronze, 0.0,
                  d.cross(axis).normalized(), d)
        for g in range(12):
            a = g * tau / 12 + tau / 24
            d = u * cos(a) + v * sin(a)
            k.disk(d * radius + axis * 0.012, 0.026, 0.008, gilt, axis, 12)
            wo.star(k, d * radius + axis * 0.018, 0.018, bronze, d.cross(axis).normalized(), d, 0.004)
        for s in range(4):
            a = s * tau / 4 + 0.3
            d = u * cos(a) + v * sin(a)
            k.rod(d * 0.12, d * (radius - 0.03), 0.008, brass, count=5)
    meridian = Vector((1, 0, 0))
    k.ring(Vector(), 1.255, 0.01, gilt, meridian, 96)
    for t in range(24):
        a = t * tau / 24
        d = Vector((0, cos(a), sin(a)))
        k.oval(d * 1.255, (0.012, 0.012, 0.012), bronze, 6, 4)
    return k


SHUTTLE_HULL = finish("Shuttle pearl hull", "EEF1F4", .35, .26)
SHUTTLE_PANEL = finish("Shuttle panel line", "B7C2CE", .45, .3)
LIVERY_ORANGE = finish("Shuttle livery orange", "F07A2A", .3, .3)
LIVERY_GOLD = finish("Shuttle livery gold", "F2C15A", .7, .25)
COCKPIT_GLASS = two_sided(finish("Shuttle canopy glass", "8EDCFF", .4, .05, .15, .38))
SCREEN_CYAN = finish("Cockpit screen cyan", "59F1FF", 0, .3, 2.0)
SCREEN_AMBER = finish("Cockpit screen amber", "FFC46A", 0, .3, 1.8)
PLASMA = finish("Plasma thruster", "9FF4FF", 0, .2, 4.0)
PLASMA_RIM = finish("Plasma thruster rim", "FFB26A", 0, .25, 2.4)
NAV_RED = finish("Nav light red", "FF3A4A", 0, .3, 2.5)
NAV_GREEN = finish("Nav light green", "3AFF8A", 0, .3, 2.5)


def _fuselage_section(z):
    keys = [(-2.2, 0.015, 0.012, 0.8), (-2.0, 0.17, 0.14, 0.8), (-1.6, 0.36, 0.3, 0.82), (-1.1, 0.5, 0.42, 0.85),
            (-0.4, 0.58, 0.49, 0.88), (0.3, 0.6, 0.5, 0.9), (0.85, 0.55, 0.46, 0.92), (1.12, 0.45, 0.38, 0.93),
            (1.2, 0.3, 0.26, 0.94)]
    for (z0, *a), (z1, *b) in zip(keys, keys[1:]):
        if z <= z1:
            t = (z - z0) / (z1 - z0)
            t = t * t * (3 - 2 * t)
            return [p + (q - p) * t for p, q in zip(a, b)]
    return keys[-1][1:]


def shuttle():
    k = Model()
    hull, gilt, brass, iron, rubber = SHUTTLE_HULL, M["gilt"], M["brass"], M["iron"], M["rubber"]
    zs = [-2.2 + 3.4 * (t / 34) ** 1.0 for t in range(35)]
    count = 28
    rings = []
    for z in zs:
        w, h, yc = _fuselage_section(z)
        ring = []
        for i in range(count):
            a = i * tau / count
            c, s = cos(a), sin(a)
            # A super-ellipse with a flatter belly.
            px = w * (abs(c) ** 0.75) * (1 if c >= 0 else -1)
            py = h * (abs(s) ** 0.8) * (1 if s >= 0 else -1) * (1.0 if s >= 0 else 0.82)
            ring.append(Vector((px, yc + py, z)))
        rings.append(ring)
    grid = [v for ring in rings for v in ring]
    panels = {}
    for r in range(len(rings) - 1):
        z = (zs[r] + zs[r + 1]) / 2
        for i in range(count):
            j = (i + 1) % count
            a = (i + 0.5) * tau / count
            side = abs(cos(a)) > 0.55 and -0.15 < sin(a) < 0.35
            if -1.02 < z < -0.9 or 0.62 < z < 0.7:
                mat = LIVERY_GOLD
            elif side and (-0.85 < z < 0.95) and (0.0 < sin(a) + 0.55 * (z + 0.85) / 1.8 < 0.32):
                mat = LIVERY_ORANGE
            elif -0.86 < z < -0.84 or 0.25 < z < 0.27:
                mat = SHUTTLE_PANEL
            else:
                mat = hull
            panels.setdefault(mat, []).append((r * count + i, r * count + j, (r + 1) * count + j, (r + 1) * count + i))
    for mat, faces in panels.items():
        # One shared grid per paint keeps the skin smooth across panels.
        k.add(grid, faces, mat, True)
    k.add(list(reversed(rings[0])), [tuple(range(count))], hull)
    tail_center = Vector((0, _fuselage_section(1.2)[2], 1.2))
    k.add([tail_center] + rings[-1], [(0, i + 1, (i + 1) % count + 1) for i in range(count)], iron)
    # Rivet lines along the livery seams.
    for z in [-0.96, 0.66] + [round(-0.8 + 0.22 * n, 2) for n in range(8)]:
        w, h, yc = _fuselage_section(z)
        for i in range(0, count, 2 if abs(z) > 0.9 or z == 0.66 else 4):
            a = i * tau / count
            c, s = cos(a), sin(a)
            p = Vector((w * (abs(c) ** 0.75) * (1 if c >= 0 else -1),
                        yc + h * (abs(s) ** 0.8) * (1 if s >= 0 else -1) * (1.0 if s >= 0 else 0.82), z))
            out = (p - Vector((0, yc, z))).normalized()
            k.oval(p + out * 0.004, (0.011, 0.011, 0.011), gilt, 6, 4)
    # Glazed bubble canopy over a lit two-seat cockpit.
    w, h, yc = _fuselage_section(-0.75)
    canopy = Vector((0, yc + h * 0.78, -0.78))
    k.oval(canopy, (0.36, 0.27, 0.62), COCKPIT_GLASS, 22, 10)
    for b in range(5):
        ang = pi * (b + 1) / 6
        path = [canopy + Vector((0.365 * sin(ang) * cos(q * pi / 12), 0.275 * sin(ang) * sin(q * pi / 12),
                                 0.625 * cos(ang))) for q in range(13)]
        k.tube(path, [0.012] * 13, gilt, 6)
    k.tube([canopy + Vector((0, 0.275 * sin(pi * q / 16), -0.625 * cos(pi * q / 16))) for q in range(17)],
           [0.016] * 17, gilt, 6)
    k.tube([canopy + Vector((0.365 * cos(q * tau / 32), 0.0, 0.625 * sin(q * tau / 32))) for q in range(32)],
           [0.02] * 32, gilt, 6, loop=True)
    tub = canopy - Y * 0.1
    k.box(tub - Y * 0.02, (0.6, 0.04, 1.05), M["navy"], 0.02)
    for s in SIDES:
        seat = tub + Vector((s * 0.15, 0.06, -0.05))
        k.box(seat, (0.2, 0.06, 0.22), LIVERY_ORANGE, 0.03)
        k.box(seat + Vector((0, 0.14, 0.11)), (0.2, 0.26, 0.05), LIVERY_ORANGE, 0.03)
        k.rod(seat + Vector((0, 0.04, -0.22)), seat + Vector((0, 0.16, -0.25)), 0.012, iron, count=6)
    dash = tub + Vector((0, 0.1, -0.42))
    k.box(dash, (0.6, 0.12, 0.14), M["iron"], 0.02, X, (Y * 0.6 + Z * 0.8).normalized())
    for i in range(5):
        k.box(dash + Vector(((i - 2) * 0.11, 0.035, 0.03)), (0.08, 0.05, 0.012),
              SCREEN_CYAN if i % 2 else SCREEN_AMBER, 0.004, X, (Y * 0.6 + Z * 0.8).normalized())
    # Swept delta wings with winglets and navigation lights.
    for s in SIDES:
        root = Vector((s * 0.5, 0.72, 0.0))
        contour = [(0, -0.75), (0, 0.85), (s * 1.25, 0.95), (s * 1.3, 0.62)]
        k.prism(root, [(a * 1.0, b) for a, b in contour], 0.05, hull, X, Z, 0.012)
        k.prism(root + Y * 0.03, [(s * 0.15, -0.35), (s * 0.15, 0.45), (s * 1.15, 0.82), (s * 1.2, 0.68)], 0.012,
                LIVERY_ORANGE, X, Z, 0.0)
        tip = root + Vector((s * 1.3, 0, 0.8))
        k.box(tip + Y * 0.17 + Z * -0.02, (0.03, 0.34, 0.3), hull, 0.012)
        k.oval(tip + Y * 0.35 + Z * 0.0, (0.03, 0.03, 0.05), NAV_GREEN if s > 0 else NAV_RED, 8, 5)
    # Twin canted tail fins with gold caps.
    for s in SIDES:
        base = Vector((s * 0.26, 1.2, 0.55))
        lean = Vector((s * 0.35, 1, 0)).normalized()
        contour = [(-0.0, -0.05), (0.0, 0.65), (0.56, 0.95), (0.6, 0.55)]
        k.prism(base, [(b, a) for a, b in contour], 0.04, hull, Z, lean, 0.01)
        k.box(base + lean * 0.58 + Z * 0.75, (0.05, 0.05, 0.42), LIVERY_GOLD, 0.02, lean.cross(Z), Z)
    # Intake nacelles and twin plasma thrusters (bells at the halo marks).
    for s in SIDES:
        axis = Z
        c = Vector((s * 0.6, 0.6, 0))
        k.turn(c, [(0.17, -0.55), (0.2, -0.5), (0.22, -0.35), (0.23, 0.6), (0.21, 1.05), (0.25, 1.22),
                   (0.27, 1.32), (0.22, 1.33)], hull, axis, 24)
        k.turn(c, [(0.165, -0.53), (0.12, -0.4), (0.0, -0.38)], iron, axis, 20)
        for b in range(9):
            a = b * tau / 9
            k.bar(c + Vector((cos(a) * 0.02, sin(a) * 0.02, -0.44)), c + Vector((cos(a + 0.4) * 0.14, sin(a + 0.4) * 0.14, -0.45)),
                  0.025, brass, 0.008)
        k.ring(c - Z * 0.53, 0.185, 0.02, gilt, Z, 24)
        k.ring(c + Z * 0.62, 0.232, 0.014, LIVERY_GOLD, Z, 24)
        k.turn(c, [(0.21, 1.33), (0.16, 1.3), (0.0, 1.22)], PLASMA, axis, 20)
        k.ring(c + Z * 1.31, 0.2, 0.018, PLASMA_RIM, Z, 24)
        k.turn(c, [(0.08, 1.1), (0.05, 1.34), (0.0, 1.37)], PLASMA, axis, 12)
        pylon = c + Vector((-s * 0.17, 0.08, 0.3))
        k.bar(pylon, Vector((s * 0.42, 0.78, 0.3)), 0.07, hull, 0.5)
        for z in (-0.3, 0.2, 0.7):
            k.oval(c + Vector((0, 0.23, z)), (0.012, 0.012, 0.012), gilt, 6, 4)
    # Tricycle landing struts with pistons and pads on the turntable.
    for foot, hip in ((Vector((0, 0, -1.25)), Vector((0, 0.58, -1.15))),
                      (Vector((-0.85, 0, 0.45)), Vector((-0.42, 0.5, 0.35))),
                      (Vector((0.85, 0, 0.45)), Vector((0.42, 0.5, 0.35)))):
        knee = foot + Y * 0.12
        k.rod(hip, knee, 0.04, iron, 0.035, 10)
        k.rod(hip.lerp(knee, 0.2), hip.lerp(knee, 0.7), 0.052, M["silver"], count=10)
        k.rod(hip + Vector((0, 0, 0.12)), knee.lerp(hip, 0.4), 0.018, brass, count=6)
        k.turn(foot, [(0.0, 0.0), (0.13, 0.0), (0.14, 0.03), (0.1, 0.06), (0.04, 0.12), (0, 0.12)], rubber, count=16)
        k.ring(foot + Y * 0.035, 0.135, 0.01, gilt, count=16)
    return k


def main():
    if bpy.app.version[:2] != (5, 3):
        raise RuntimeError(f"Expected Blender 5.3, got {bpy.app.version_string}")
    wanted = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else None

    def go(stem):
        return wanted is None or stem in wanted

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    if go("ocean_container"):
        unit = ((-0.506, 0.0, -0.506), (0.506, 1.001, 0.523))
        ship("ocean_container", {
            "Red": freight_box("Red", "A83D3D", "70262A"),
            "Blue": freight_box("Blue", "225E83", "193C59"),
            "Navy": freight_box("Navy", "263F5D", "14293C"),
            "Teal": freight_box("Teal", "187E7B", "155757"),
            "Ochre": freight_box("Ochre", "D39926", "A0681C"),
            "Passage": wo.open_container()},
            {"Red": unit, "Blue": unit, "Navy": unit, "Teal": unit, "Ochre": unit,
             "Passage": ((-1.8, 0.0, -2.16), (1.8, 4.36, 2.16))})
    if go("ocean_liner"):
        ship("ocean_liner", ocean_liner(),
             {"Liner": ((-18.1, -2.3, -4.83), (18.1, 16.4, LINER_Z_LIMIT)),
              "Gangway": ((-7.3, -0.6, 3.5), (2.6, 6.6, LINER_Z_LIMIT)),
              "Pontoon": ((1.0, -2.3, 3.5), (5.2, 3.2, LINER_Z_LIMIT))})
    if go("foundry_lava_cliffs"):
        rock, lava = lava_cliffs()
        ship("foundry_lava_cliffs", {"BasaltCliffs": rock, "LavaCascades": lava},
             {"BasaltCliffs": ((29.6, -5.5, -31.0), (46.0, 18.0, 31.0)),
              "LavaCascades": ((29.6, -2.0, -15.0), (40.0, 12.0, 10.0))})
    if go("orbital_carousel_terrace"):
        terrace, ride = carousel_terrace()
        ship("orbital_carousel_terrace", {"CarouselTerrace": terrace, "Carousel": ride},
             {"CarouselTerrace": ((-6.3, -6.2, -6.3), (6.3, 7.0, 6.3)),
              "Carousel": ((-3.6, 0.0, -3.6), (3.6, 7.0, 3.6))})
    if go("orbital_orrery_planets"):
        ship("orbital_orrery_planets", {"BinaryArmillary": orrery_planets()},
             {"BinaryArmillary": ((-1.36, -1.36, -1.36), (1.36, 1.36, 1.36))})
    if go("orbital_shuttle"):
        ship("orbital_shuttle", {"MeridianShuttle": shuttle()},
             {"MeridianShuttle": ((-1.85, 0.0, -2.22), (1.85, 1.87, 1.52))})


# ------------------------------------------------------------ Tidal Observatory
# Runs last: the tidal kit resets the factory scene and its materials.

def tidal_mezzanine():
    import hero_tidal_reef as tr
    V, UP, bez, taper, _polar = tr.V, tr.UP, tr.bez, tr.taper, tr._polar
    MEZ_A0, MEZ_A1, MEZ_RI, MEZ_RO, MEZ_TOP = tr.MEZ_A0, tr.MEZ_A1, tr.MEZ_RI, tr.MEZ_RO, tr.MEZ_TOP
    HUB_Z = -1.30
    # interior.gd: the gallery slab is a 0.86 x 0.42 beam centred on
    # (y 6.23, z -10.55), so its floor is y 6.44 between z -10.98 and
    # -10.12. The two balustrade openings are |x| 2.70 .. 3.95.
    FLOOR = 6.23 + 0.21
    FRONT = -10.55 + 0.43 - HUB_Z
    BACK = -10.55 - 0.43 - HUB_Z
    OPEN_IN, OPEN_OUT = 2.70, 3.95
    CENTRE = (OPEN_IN + OPEN_OUT) / 2
    WIDTH = 1.17          # handrails at |x| 2.74 and 3.91, beside the newels

    def stair_path(side):
        start = _polar(2.70, MEZ_A0 if side < 0 else MEZ_A1, MEZ_TOP)
        end = V((side * CENTRE, FLOOR, FRONT))
        return bez(start, start + V((side * 1.9, 0.0, -0.9)), end + V((0.0, -0.35, 3.2)), end, 40)

    tr.reset()
    k = tr.Kit()
    finish_t = tr.finish
    brass = k.mat(finish_t("MezzanineBrass", "e2a24e", 0.92, 0.26))
    gilt = k.mat(finish_t("MezzanineGilt", "ffd48a", 0.95, 0.2))
    enamel = k.mat(finish_t("DeepTealEnamel", "15485e", 0.25, 0.35, double=True))
    deck = k.mat(finish_t("ParquetDeck", "6d3f35", 0.1, 0.45, double=True))
    ivory = k.mat(finish_t("IvoryFascia", "f4e6cf", 0.1, 0.4))
    pearl = k.mat(finish_t("PearlShell", "ffc2dc", 0.2, 0.25, 0.9, double=True))
    glow = k.mat(finish_t("PearlGlow", "fff1d6", 0.0, 0.3, 3.2))
    sea = k.mat(finish_t("SeaGlowStrip", "7ef4ff", 0.0, 0.3, 2.4))
    seg = 72
    arc_range = ((90 - MEZ_A1) * pi / 180, (90 - MEZ_A0) * pi / 180)
    section = [(MEZ_RI, 4.02), (MEZ_RO - 0.25, 4.0), (MEZ_RO, 4.06), (MEZ_RO + 0.07, 4.16), (MEZ_RO + 0.07, 4.30),
               (MEZ_RO, MEZ_TOP), (MEZ_RI, MEZ_TOP), (MEZ_RI - 0.04, 4.32), (MEZ_RI - 0.04, 4.10)]
    k.lathe(V(), section + [section[0]], enamel, seg, arc=arc_range)
    k.lathe(V(), [(MEZ_RI + 0.02, MEZ_TOP + 0.01), (MEZ_RO - 0.02, MEZ_TOP + 0.01)], deck, seg, arc=arc_range)
    # Gilt clamp flange: the deck's inner edge seats on the tank acrylic.
    k.lathe(V(), [(1.875, 3.99), (MEZ_RI, 3.99), (MEZ_RI, 4.04), (1.875, 4.04), (1.875, 3.99)], gilt, seg,
            arc=arc_range)
    for r in (MEZ_RI + 0.18, (MEZ_RI + MEZ_RO) / 2, MEZ_RO - 0.18):
        k.tube([_polar(r, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 60, MEZ_TOP + 0.018) for i in range(61)],
               0.016, gilt, 5, flat=0.4)
    for r, y, g in ((MEZ_RO + 0.09, 4.30, 0.05), (MEZ_RO + 0.09, 4.14, 0.04), (MEZ_RI - 0.05, 4.30, 0.035)):
        k.tube([_polar(r, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, y) for i in range(73)], g, gilt, 8)
    k.tube([_polar(MEZ_RO - 0.12, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, 3.985) for i in range(73)], 0.03, sea, 6,
           flat=0.5)
    n = 26
    for i in range(n):
        a = MEZ_A0 + (MEZ_A1 - MEZ_A0) * (i + 0.5) / n
        d = _polar(1, a, 0)
        root = _polar(MEZ_RO + 0.10, a, 4.03)
        k.scallop(root, UP, d, 0.24, 0.85, 5, pearl if i % 2 else ivory, rows=3, depth=0.02, cup=0.12)
    # Scroll brackets spring from the tank's pressure collar (r 1.86,
    # y 3.50-3.75) and keep 3.5 m of headroom outside it.
    for i in range(7):
        a = MEZ_A0 + 8 + (MEZ_A1 - MEZ_A0 - 16) * i / 6
        p = [_polar(1.86, a, 3.64), _polar(2.35, a, 3.64), _polar(2.95, a, 3.9), _polar(3.25, a, 3.99)]
        k.tube(bez(*p, 14), taper(0.085, 0.05, 14), brass, 8, flat=0.55)
        k.lathe(_polar(1.86, a, 3.64), [(0.0, -0.06), (0.11, -0.06), (0.12, 0.0), (0.11, 0.06), (0.0, 0.06)],
                gilt, 10, axis=_polar(1, a, 0))
        scroll = [_polar(2.45 + 0.13 * cos(t * 4.2), a, 3.74 + 0.12 * sin(t * 4.2) * (1 - t * 0.6)) for t in
                  (j / 12 for j in range(13))]
        k.tube(scroll, taper(0.04, 0.018, 13), gilt, 6)
        k.ellipsoid(_polar(2.7, a, 3.64), (0.05, 0.065, 0.05), glow, 8, 5)
    newels = 11
    for i in range(newels):
        a = MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / (newels - 1)
        base = _polar(MEZ_RO - 0.06, a, MEZ_TOP)
        k.lathe(base, [(0.0, 0.0), (0.09, 0.0), (0.09, 0.08), (0.06, 0.12), (0.05, 0.85), (0.075, 0.9),
                       (0.075, 1.0), (0.05, 1.04), (0.0, 1.06)], brass, 12)
        k.lathe(base + UP * 1.06, [(0.0, 0.0), (0.045, 0.0), (0.03, 0.06), (0.0, 0.08)], gilt, 8)
        k.ellipsoid(base + UP * 1.2, (0.085, 0.1, 0.085), glow, 12, 7)
        if i == newels - 1:
            continue
        b = MEZ_A0 + (MEZ_A1 - MEZ_A0) * (i + 0.5) / (newels - 1)
        hub = _polar(MEZ_RO - 0.06, b, MEZ_TOP + 0.08)
        tang = _polar(1, b + 90, 0)
        half = 0.5 * (MEZ_RO - 0.06) * (MEZ_A1 - MEZ_A0) / (newels - 1) * pi / 180 - 0.1
        for j in range(9):
            ang = pi * (j + 0.5) / 9
            tip = hub + tang * cos(ang) * half + UP * sin(ang) * 0.72
            k.tube([hub, tip], [0.016, 0.01], gilt, 5)
        k.tube([hub + tang * half * cos(pi * q / 16) + UP * 0.72 * sin(pi * q / 16) for q in range(17)],
               0.018, brass, 6)
        k.lathe(hub, [(0.0, -0.02), (0.11, -0.02), (0.11, 0.02), (0.0, 0.04)], gilt, 12, axis=_polar(1, b, 0))
    for y, g in ((MEZ_TOP + 0.98, 0.05), (MEZ_TOP + 0.08, 0.03)):
        k.tube([_polar(MEZ_RO - 0.06, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, y) for i in range(73)], g, brass, 10)
    k.tube([_polar(MEZ_RI + 0.05, MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 72, MEZ_TOP + 0.85) for i in range(73)],
           0.04, brass, 8)
    for i in range(19):
        a = MEZ_A0 + (MEZ_A1 - MEZ_A0) * i / 18
        b0 = _polar(MEZ_RI + 0.05, a, MEZ_TOP)
        k.tube([b0, b0 + UP * 0.85], [0.03, 0.022], brass, 6)
    for i in range(5):
        a = MEZ_A0 + 15 + (MEZ_A1 - MEZ_A0 - 30) * i / 4
        b0 = _polar(MEZ_RO + 0.02, a, MEZ_TOP + 1.18)
        top = _polar(MEZ_RO + 0.02, a, 12.45)
        k.tube([b0, top], 0.032, brass, 8)
        for y in (5.9, 8.0, 10.2, 12.2):
            c = _polar(MEZ_RO + 0.02, a, y)
            k.lathe(c, [(0.0, -0.07), (0.06, -0.07), (0.085, 0.0), (0.06, 0.07), (0.0, 0.07)], gilt, 10)
    # Twin sweeping stairs. Each top step is the gallery's front edge and
    # each landing is exactly the balustrade opening, floor flush at 6.44.
    stair_ends = []
    for side in (-1, 1):
        path = stair_path(side)
        tangents = [(path[min(i + 1, 39)] - path[max(i - 1, 0)]) for i in range(40)]
        outer_l, outer_r, rail_l, rail_r = [], [], [], []
        for i, p in enumerate(path):
            t = V((tangents[i].x, 0, tangents[i].z)).normalized()
            s = t.cross(UP)
            outer_l.append(p - s * WIDTH / 2)
            outer_r.append(p + s * WIDTH / 2)
            rail_l.append(p - s * WIDTH / 2 + UP * 0.95)
            rail_r.append(p + s * WIDTH / 2 + UP * 0.95)
        steps = 14
        for j in range(steps):
            i0 = int(j * 39 / steps)
            i1 = int((j + 1) * 39 / steps)
            p0, p1 = path[i0], path[i1]
            t = V((p1.x - p0.x, 0, p1.z - p0.z))
            run = t.length
            t.normalize()
            s = t.cross(UP)
            tread_y = min(FLOOR - 0.035, p0.y + (p1.y - p0.y) * 0.5 + 0.02)
            c = V(((p0.x + p1.x) / 2, tread_y, (p0.z + p1.z) / 2))
            k.rbox(c, (WIDTH - 0.06, 0.07, run + 0.04), deck, 0.02, (s, UP, t), 2)
            k.tube([c - s * (WIDTH / 2 - 0.05) + t * (run / 2) + UP * 0.04,
                    c + s * (WIDTH / 2 - 0.05) + t * (run / 2) + UP * 0.04], 0.018, gilt, 5)
        for edge in (outer_l, outer_r):
            k.tube([q - UP * 0.16 for q in edge], 0.10, enamel, 8, flat=1.8)
            k.tube([q - UP * 0.36 for q in edge], 0.05, gilt, 6)
        soffit = [path[i] - UP * 0.30 for i in range(40)]
        k.tube(soffit, 0.12, enamel, 8, flat=0.35)
        for rail in (rail_l, rail_r):
            k.tube(rail, 0.04, brass, 8)
            for i in range(2, 38, 3):
                k.tube([rail[i] - UP * 0.93, rail[i]], [0.025, 0.018], brass, 6)
            for i in range(0, 39, 6):
                k.ellipsoid(rail[i] + UP * 0.14, (0.06, 0.07, 0.06), glow, 8, 5)
                k.tube([rail[i], rail[i] + UP * 0.08], 0.03, gilt, 6)
            k.lathe(rail[-1], [(0.0, -0.05), (0.055, -0.04), (0.055, 0.03), (0.0, 0.05)], gilt, 10)
        k.tube([path[i] - UP * (0.42 + 0.25 * sin(pi * i / 39)) for i in range(40)], 0.06, brass, 8)
        # Landing: interior.gd's gallery slab already fills the opening, so
        # the flight only lays a 12 mm parquet threshold on it between the
        # newels; its top step meets the slab's front edge at floor level.
        cx = side * CENTRE
        span = OPEN_OUT - OPEN_IN - 0.14
        depth = FRONT - BACK - 0.08
        k.box(V((cx, FLOOR + 0.006, FRONT - depth / 2)), (span, 0.012, depth), deck)
        for edge in (-1, 1):
            k.box(V((cx + edge * (span / 2 + 0.01), FLOOR + 0.006, FRONT - depth / 2)), (0.02, 0.014, depth), gilt)
        stair_ends.append(path[-1])
    for side in (-1, 1):
        tr._chandelier(k, V((side * 6.8, 11.95, 0.0)), brass, gilt, pearl, glow, False)
    obj = k.build("MezzanineBridge")
    for p in k.v:
        r = V((p.x, 0, p.z)).length
        assert p.y >= 3.50 or r < 1.9, ("mezzanine below 3.5 m headroom", tuple(p))
    for end in stair_ends:
        world = (end.x, end.y, end.z + HUB_Z)
        assert abs(abs(end.x) - CENTRE) < 1e-6 and abs(end.y - FLOOR) < 1e-6 and abs(world[2] + 10.12) < 1e-6, world
        print(f"STAIR top step world ({world[0]:.3f}, {world[1]:.3f}, {world[2]:.3f}) "
              f"= gallery front edge, opening |x| {OPEN_IN}-{OPEN_OUT}", flush=True)
    tr.export(obj, "tidal_mezzanine_bridge.glb", (-8.2, 3.5, -9.75), (8.2, 12.5, 1.6), 150000)
    verify("tidal_mezzanine_bridge", {"MezzanineBridge": ((-8.2, 3.5, -9.75), (8.2, 12.5, 1.6))})


if __name__ == "__main__":
    main()
    wanted = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else None
    if wanted is None or "tidal_mezzanine_bridge" in wanted:
        tidal_mezzanine()
