"""The Sun Gate of the citadel, the workshop flags and the tonic stand.
Blender 5.3 --background --factory-startup --python scripts/blender/works_gate_and_flags.py
Godot metres, Y up. Named mesh origins are gameplay pivots.
"""
import sys
from math import cos, sin, pi, tau
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import confetti_works as cw
from prop_mesh import box, beam, cylinder, lathe, material, mesh, tube_ring

X, Y, Z, V = cw.X, cw.Y, cw.Z, cw.V
SIDES = (-1, 1)
# Clockwise from the left, as the four workshops stand in the valley.
LOCKS = [-66, -24, 24, 66]
REACH = 20.6


def way(degrees, r):
    a = degrees * pi / 180
    return V((r * sin(a), r * cos(a), 0))


def arc(start, end, r, z, width, mat, n=36, sides=10):
    cw.pipe([way(start + (end - start) * i / n, r) + Z * z for i in range(n + 1)], width, mat, sides)


def gate():
    # A half crown over the sleeping sun: two brass rails, rivets, four lock housings.
    arc(-92, 92, REACH + 1.15, 0, .52, cw.brass)
    arc(-92, 92, REACH - 1.15, 0, .52, cw.brass)
    arc(-92, 92, REACH, -.35, .9, cw.iron)
    for i in range(47):
        d = way(-92 + 4 * i, 1)
        cw.oval(d * REACH + Z * .5, [.2] * 3, cw.gold, 8)
    for side in SIDES:
        foot = way(92 * side, REACH)
        box("Foot", foot - Y * 1.3, (4.6, 2.6, 2.6), cw.bronze, .22)
        box("Foot band", foot - Y * .2, (5.1, .55, 3.0), cw.gold, .12)
    for i, a in enumerate(LOCKS):
        p = way(a, REACH)
        cylinder("Housing", p + Z * .2, Z, 4.15, 1.9, cw.iron, 48)
        tube_ring("Bezel", p + Z * 1.2, Z, 3.86, .42, cw.gold, 56, 10)
        tube_ring("Inner bezel", p + Z * 1.32, Z, 3.2, .17, cw.bronze, 48, 8)
        for j in range(12):
            d = V((sin(j * tau / 12), cos(j * tau / 12), 0))
            cw.oval(p + d * 4.02 + Z * 1.0, [.3] * 3, cw.brass, 8)
        # Short rays outside, so a lit lock reads as a small sun.
        for j in range(-3, 4):
            d = way(a + 0, 1).normalized()
            turn = j * 24 * pi / 180
            ray = V((d.x * cos(turn) + d.y * sin(turn), d.y * cos(turn) - d.x * sin(turn), 0))
            tip = 2.5 if j % 2 == 0 else 1.6
            beam("Ray", p + ray * 4.1, p + ray * (4.1 + tip), .62, .5, cw.gold if j % 2 == 0 else cw.brass)
    cw.finish("SunGate")
    glass = material("Lock glass", "3a3340", .1, .22)
    for i, a in enumerate(LOCKS):
        p = way(a, REACH) + Z * 1.15
        cw.oval(p, (3.1, 3.1, .85), glass, 40)
        cw.finish("Lock%d" % i, p)


def flag():
    lathe("Socket", (0, 0, 0), Y, [(.44, 0), (.44, .5), (.3, .62), (.3, 1.2), (.0, 1.2), (.0, 0)], cw.iron, 20)
    cylinder("Pole", (0, 7.6, 0), Y, .15, 14.6, cw.brass, 14)
    for y in (1.3, 5.2, 9.1):
        tube_ring("Collar", (0, y, 0), Y, .16, .055, cw.gold, 18)
    cylinder("Pulley", (0, 14.5, 0), X, .3, .2, cw.bronze, 20)
    cw.oval((0, 15.25, 0), (.36, .48, .36), cw.gold, 16)
    for i in range(8):
        d = V((sin(i * tau / 8), 0, cos(i * tau / 8)))
        beam("Finial ray", V((0, 15.2, 0)) + d * .3, V((0, 15.2, 0)) + d * .72, .13, .1, cw.gold)
    cw.finish("Pole")
    # A long pennant with a swallow tail. The game waves it and paints the sun.
    w, h, nx, ny = 7.6, 4.3, 26, 12
    cloth = material("Bunting", "ffffff", 0, .8)
    verts, faces, uv = [], [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            reach = w - 1.5 * (1 - abs(2 * v - 1)) * max(0, u * 1.0) ** 6
            verts.append((.17 + u * reach, -h * v, 0))
            uv.append((u, v))
            if i and j:
                k = j * (nx + 1) + i
                faces.append((k - nx - 2, k - 1, k, k - nx - 1))
    obj = mesh("Cloth", verts, faces, cloth, True)
    layer = obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.loops:
        layer.data[loop.index].uv = uv[loop.vertex_index]
    cw.finish("Cloth")


def stand():
    glow = material("Sun tonic", "ffa11f", .05, .12, 1.7)
    ribbon = material("Ribbon", "19a7a0", 0, .6)
    for y, w, h, d, m in [(.1, 3.5, .2, 1.72, cw.iron), (.26, 3.3, .14, 1.56, cw.brass), (.72, 3.1, .82, 1.42, cw.red),
                          (1.18, 3.42, .15, 1.66, cw.gold)]:
        box("Counter", (0, y, 0), (w, h, d), m, .06)
    for i in range(-3, 4):
        x = i * .43
        cylinder("Fluting", (x, .72, .715), Y, .05, .7, cw.gold, 10)
    cw.sun((0, .74, .79), .27, False)
    for side in SIDES:
        for z in (-.62, .62):
            cylinder("Post", (side * 1.5, 2.0, z), Y, .075, 1.66, cw.brass, 14)
            for y in (1.34, 2.72):
                cylinder("Socket", (side * 1.5, y, z), Y, .125, .16, cw.bronze, 14)
    # A striped canopy with a gold edge.
    box("Canopy beam", (0, 2.86, 0), (3.42, .16, 1.66), cw.iron, .05)
    for i in range(9):
        x = (i - 4) * .386
        m = cw.red if i % 2 == 0 else cw.gold
        for side in SIDES:
            beam("Awning", (x, 3.42, 0), (x, 2.86, side * 1.12), .384, .07, m)
            cw.oval((x, 2.84, side * 1.13), (.19, .13, .06), m, 10)
    cylinder("Ridge", (0, 3.45, 0), X, .1, 3.6, cw.brass, 14)
    for side in SIDES:
        cw.oval((side * 1.85, 3.45, 0), [.16] * 3, cw.gold, 12)
    box("Signboard", (0, 3.12, 1.2), (3.02, .5, .13), cw.iron, .05)
    for y in (2.9, 3.34):
        box("Sign rim", (0, y, 1.275), (2.96, .045, .04), cw.gold, .012)
    for side in SIDES:
        beam("Sign bracket", (side * 1.35, 3.12, 1.14), (side * 1.35, 2.95, .8), .07, .07, cw.bronze)
    # Small bottles at the back.
    for i in range(5):
        x = (i - 2) * .5
        lathe("Vial", (x, 1.26, -.45), Y, [(0, 0), (.1, 0), (.12, .06), (.12, .24), (.045, .34), (.045, .43), (0, .43)], glow, 14)
        cylinder("Cork", (x, 1.72, -.45), Y, .05, .08, cw.leather, 10)
    # Cushions for the two offers.
    for side in SIDES:
        cylinder("Tray", (side * .82, 1.28, .22), Y, .42, .07, cw.brass, 28)
        tube_ring("Tray rim", (side * .82, 1.32, .22), Y, .41, .03, cw.gold, 28)
    cw.finish("TonicStand")
    lathe("Flask", (0, 0, 0), Y, [(0, 0), (.24, 0), (.33, .1), (.36, .28), (.3, .48), (.13, .62), (.11, .8), (0, .8)], glow, 28)
    tube_ring("Neck", (0, .64, 0), Y, .13, .035, cw.gold, 22)
    tube_ring("Belly", (0, .28, 0), Y, .36, .028, cw.gold, 32)
    cylinder("Stopper", (0, .87, 0), Y, .1, .16, cw.leather, 14)
    cw.sun((0, .28, .33), .15, False)
    cw.finish("Bottle")
    cw.sun((0, .47, 0), .24, False)
    for side in SIDES:
        beam("Ribbon", (side * .05, .72, -.05), (side * .2, 1.0, -.08), .12, .025, ribbon)
    lathe("Medal foot", (0, 0, 0), Y, [(0, 0), (.26, 0), (.24, .06), (.05, .1), (.04, .2), (0, .2)], cw.brass, 24)
    cw.finish("Medal")


for name, build in {"valley_sun_gate": gate, "valley_flag": flag, "valley_tonic_stand": stand}.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cw.palette()
    build()
    path = cw.OUT / (name + ".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_materials="EXPORT",
        export_normals=True, export_texcoords=name == "valley_flag", export_animations=False, export_cameras=False, export_lights=False)
    print("BUILT", name, path.stat().st_size, {o.name: len(o.data.polygons) for o in bpy.context.scene.objects}, flush=True)
