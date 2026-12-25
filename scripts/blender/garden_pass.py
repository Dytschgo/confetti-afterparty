"""Build the Winter Garden pneumatic arch. In Godot, +Z faces the player.

blender -b --factory-startup --python-exit-code 1 --python scripts/blender/garden_pass.py
"""
from math import cos, sin, pi, tau
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import box, cylinder, material, merge, mesh, tube_ring

ROOT = Path(__file__).resolve().parents[2]
SPRING = 1.85
Z = (0, 0, 1)
Y = (0, 1, 0)


def arc(name, profile, finish, steps=40):
    """Half turn with closed ends and a bevel drawn directly into the profile."""
    vertices = []
    faces = []
    n = len(profile)
    for i in range(steps + 1):
        a = i * pi / steps
        for r, z in profile:
            vertices.append((r*cos(a), SPRING + r*sin(a), z))
        if i:
            for j in range(n):
                u = n*(i-1) + j
                v = n*(i-1) + (j+1) % n
                faces.append((u, u+n, v+n, v))
    faces.extend([tuple(range(n)), tuple(reversed(range(n*steps, n*(steps+1))))])
    return mesh(name, vertices, faces, finish)


def leaf(x, y, z, angle, length, width, finish):
    # Stamped metal with a raised midrib. The two facets catch opposing lights.
    profile = [(0, 0), (.28, -.45), (.57, -.5), (1, 0), (.57, .5), (.28, .45), (.44, 0)]
    points = [(x + length*u*cos(angle) - width*v*sin(angle),
               y + length*u*sin(angle) + width*v*cos(angle),
               z + (.016 if i == 6 else 0)) for i, (u, v) in enumerate(profile)]
    faces = [(i, (i+1) % 6, 6) for i in range(6)]
    faces.append(tuple(reversed(range(6))))
    return mesh("Laurel", points, faces, finish)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ink = material("Oxidized steel", "103441", .35, .39)
    jade = material("Conservatory enamel", "19645f", .2, .26)
    gold = material("Champagne brass", "e2b366", .65, .3)
    opal = material("Honey opal", "ffe5a1", .04, .31, .78)
    mint = material("Mint capillary", "72ebce", .09, .28, .59)
    parts = []
    add = parts.append

    def trim(name, lo, hi, back, front, finish):
        bevel = min(.009, .28*(hi-lo))
        add(arc(name, [(lo,back),(hi,back),(hi,front-bevel),
                       (hi-bevel,front),(lo+bevel,front),(lo,front-bevel)], finish))

    trim("Architrave", .707, .939, -.152, .049, ink)
    trim("Enamel frieze", .754, .909, .045, .066, jade)
    trim("Rolled rim", .906, .95, -.141, .084, gold)
    trim("Inner bead", .747, .766, .046, .089, gold)
    trim("Diffuser", .695, .743, -.113, .081, opal)
    for side in (-1, 1):
        x = side*.822
        add(box("Stanchion", (x,.93,-.051), (.232,1.86,.202), ink, .015))
        add(box("Glazed fascia", (x,.992,.05), (.188,1.716,.044), jade, .008))
        add(box("Light guide", (side*.719,1.036,-.015), (.048,1.65,.19), opal,.009))
        add(box("Brass arris", (side*.928,1.036,-.028), (.044,1.65,.224), gold,.009))
        add(box("Shoe", (x,.124,-.001), (.296,.248,.32), ink,.023))
        for y in (.07,.241,SPRING):
            add(box("Ferrule", (x,y,0), (.298,.047,.316), gold,.009))
        # A sealed pressure line interrupted by a bronze gauge.
        add(cylinder("Transfer line", (x,1.04,.091), Y,.042,1.59,mint,14,False))
        for y in (.29,.55,.975,1.245,1.677,1.807):
            add(cylinder("Hose union", (x,y,.091), Y,.062,.046,gold,12,False))
        for y in (.399,.702,.815,1.38,1.5):
            for sign in (-1,1):
                add(leaf(x+sign*.018,y,.119,pi/2-sign*.61,.129,.057,gold))
        add(cylinder("Gauge pod",(x,1.11,.089),Z,.119,.115,ink,24,False))
        add(tube_ring("Gauge rim",(x,1.11,.149),Z,.097,.016,gold,24,6))
        add(cylinder("Gauge face",(x,1.11,.148),Z,.084,.009,opal,24,False))
        for j in range(7):
            a = pi*j/6
            add(cylinder("Index",(x+.066*cos(a),1.11+.066*sin(a),.154),Z,.006,.005,ink,6,False))
        add(leaf(x,1.11,.153,.93,.064,.024,ink))
        add(cylinder("Spindle",(x,1.11,.158),Z,.013,.011,gold,10,False))
        for i in range(9):
            a = .042 + .141*i
            angle = a if side == 1 else pi-a
            for direction in (-1,1):
                tick = angle + side*(pi*.5 + .51*direction)
                add(leaf(.827*cos(angle),SPRING+.827*sin(angle),.065,tick,.118,.046,
                         mint if i%3==1 else gold))

    # The rosette doubles as a round pneumatic hub above the opening.
    h = 2.668
    add(cylinder("Floral boss",(0,h,.071),Z,.215,.078,ink,32,False))
    add(tube_ring("Boss bead",(0,h,.111),Z,.197,.013,gold,32,6))
    for i in range(12):
        a = tau*i/12
        add(leaf(.028*cos(a),h+.028*sin(a),.109,a,.15,.067,opal if i%2==0 else mint))
    add(cylinder("Hub",(0,h,.13),Z,.062,.043,gold,18,False))
    add(cylinder("Jewel",(0,h,.15),Z,.04,.02,jade,16,False))

    obj = merge("GardenPass", parts)
    bpy.context.view_layer.update()
    assert not obj.data.validate()
    obj.data.calc_loop_triangles()
    assert all(tri.area > 1e-10 for tri in obj.data.loop_triangles)
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    low = tuple(min(p[i] for p in pts) for i in range(3))
    high = tuple(max(p[i] for p in pts) for i in range(3))
    assert max(abs(low[0]), high[0]) <= .975 and abs(low[2]) < 1e-5 and high[2] <= 2.9
    assert max(abs(low[1]), high[1]) < .18
    print("GARDEN", len(obj.data.loop_triangles), len(obj.data.materials), low, high, flush=True)
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets/props/garden-pass.glb"), export_format="GLB",
                              export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)


if __name__ == "__main__":
    build()
