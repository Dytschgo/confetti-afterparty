"""Name board of the Arctic Passage, carried by a brass crossbar between the
two lantern posts of assets/props/polar-beacon.glb.

Run with Blender --background --factory-startup --python this_file.py.
Authored in Godot metres (+Y up, +Z front), origin at the foot of the beacon.
"""
from math import cos, sin, pi, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector as V

OUT = Path(__file__).resolve().parents[2] / "assets/props/aurora-passage-sign.glb"
POST, BAR, MID = 1.6, 2.585, 2.915   # lantern centre, crossbar height, board centre
bpy.ops.wm.read_factory_settings(use_empty=True)


def paint(name, rgb, metal, rough, glow=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = [(int(rgb[i:i+2], 16)/255)**2.2 for i in (0, 2, 4)] + [1]
    b.inputs["Base Color"].default_value = c
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if glow:
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = glow
    return m


BRASS = paint("Sign brass", "efb557", .52, .31)
DARK = paint("Sign bronze", "8f5a2c", .5, .36)
BOARD = paint("Sign enamel", "14284a", .12, .42)
ICE = paint("Sign ice", "7df5ec", .0, .3, 1.0)
bm = bmesh.new()
SLOTS = [BRASS, DARK, BOARD, ICE]


def put(points, faces, mat):
    vs = [bm.verts.new((p[0], -p[2], p[1])) for p in points]
    for f in faces:
        q = bm.faces.new([vs[i] for i in f])
        q.material_index = SLOTS.index(mat)


def prism(outline, z0, z1, mat, inset=0.0, lip=0.0):
    """Extrude an XY outline from z0 to z1 with a bevelled face on both sides."""
    c = sum((V(p) for p in outline), V((0, 0)))/len(outline)
    n = len(outline)
    small = [V(p)+(c-V(p)).normalized()*inset for p in outline]
    rings = [(small, z0), (outline, z0+lip), (outline, z1-lip), (small, z1)]
    pts = [(p[0], p[1], z) for r, z in rings for p in r]
    faces = [tuple(range(n)), tuple(reversed(range(3*n, 4*n)))]
    for k in range(3):
        for i in range(n):
            j = (i+1) % n
            faces.append((k*n+i, (k+1)*n+i, (k+1)*n+j, k*n+j))
    put(pts, faces, mat)


def tube(path, r, mat, n=10):
    path = [V(p) for p in path]
    pts, faces = [], []
    for i, p in enumerate(path):
        d = (path[min(i+1, len(path)-1)]-path[max(i-1, 0)]).normalized()
        side = V((0, 0, 1))
        up = d.cross(side).normalized()
        rr = r[i] if isinstance(r, list) else r
        pts += [p+rr*(cos(tau*k/n)*up+sin(tau*k/n)*side) for k in range(n)]
    for i in range(len(path)-1):
        for k in range(n):
            q = (k+1) % n
            faces.append((i*n+k, i*n+q, (i+1)*n+q, (i+1)*n+k))
    faces += [tuple(reversed(range(n))), tuple(range(len(pts)-n, len(pts)))]
    put(pts, faces, mat)


def cut(w, h, c):
    return [(-w+c, -h), (w-c, -h), (w, -h+c), (w, h-c), (w-c, h), (-w+c, h), (-w, h-c), (-w, -h+c)]


def at(shape, x, y):
    return [(p[0]+x, p[1]+y) for p in shape]


# Crossbar with collars, gripping the iron rims of both lanterns.
tube([(-POST+.2, BAR, 0), (POST-.2, BAR, 0)], .034, BRASS, 12)
for x in (-1.12, -.56, 0, .56, 1.12):
    tube([(x-.05, BAR, 0), (x-.03, BAR, 0), (x+.03, BAR, 0), (x+.05, BAR, 0)], [.036, .055, .055, .036], DARK, 12)
for s in (-1, 1):
    # A square clamp round the lantern rim (0.48 m), in four bars.
    for z in (-.262, .262):
        prism(at(cut(.285, .043, .012), s*POST, BAR), z-.022, z+.022, BRASS, .008, .008)
    for x in (-.262, .262):
        prism(at(cut(.022, .043, .006), s*POST+x, BAR), -.262, .262, BRASS, .004, .004)
    # Scroll that braces the board on the bar.
    curl = []
    for i in range(26):
        t = i/25
        a = -pi*.5+t*2.15*pi
        r = .150*(1-t)+.030
        curl.append((s*(1.235-r*cos(a)*.55+.02), BAR+.175+r*sin(a), 0))
    tube(curl, [.020-.008*i/25 for i in range(26)], BRASS, 8)
# Posts between bar and board, then the framed board.
for x in (-.84, 0, .84):
    prism(at(cut(.035, .07, .008), x, BAR+.09), -.03, .03, DARK, .006, .006)
prism(at(cut(1.17, .215, .07), 0, MID), -.052, .052, BRASS, .018, .016)
prism(at(cut(1.13, .175, .055), 0, MID), -.066, .066, BOARD, .010, .010)
for s in (-1, 1):
    prism([(s*.985+dx, MID+dy) for dx, dy in ((0, -.075), (.045, 0), (0, .075), (-.045, 0))], -.079, .079, ICE, .018, .012)
# A polar star rises behind the top edge.
rays = []
for i in range(9):
    a = pi*i/8
    r = .27 if i % 2 == 0 else .17
    r = .33 if i == 4 else r
    w = .055
    d, e = V((cos(a), sin(a))), V((-sin(a), cos(a)))
    base = V((0, MID+.195))
    prism([tuple(base+e*w*-.5), tuple(base+d*r*.5-e*w*.5), tuple(base+d*r), tuple(base+d*r*.5+e*w*.5), tuple(base+e*w*.5)],
          -.022, .022, BRASS if i % 2 == 0 else DARK, .010, .008)
half = [(.085*cos(pi*i/12), MID+.20+.085*sin(pi*i/12)) for i in range(13)]
prism(half, -.042, .042, ICE, .02, .014)

bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
mesh = bpy.data.meshes.new("PassageSign")
bm.to_mesh(mesh)
for m in SLOTS:
    mesh.materials.append(m)
item = bpy.data.objects.new("PassageSign", mesh)
bpy.context.collection.objects.link(item)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True)
print("SIGN", sum(len(p.vertices)-2 for p in mesh.polygons), "triangles")
