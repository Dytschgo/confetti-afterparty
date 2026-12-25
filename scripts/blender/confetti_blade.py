"""Curtain Call's folding blade. Blender 5.3, headless.

    blender -b --factory-startup --python-exit-code 1 -P scripts/blender/confetti_blade.py
    ... -- --out game/factory/boss/assets/confetti_blade.glb

Work in millimetres (thickness, distance out of bell, height). Blender +Y
becomes Godot -Z. All parts share the bell origin so cleaner_rig.gd can
spread the leaves independently without moving the point off the attack ray.
"""
import argparse
import json
import struct
import sys
from math import cos, sin, tau
from pathlib import Path

import bmesh
import bpy

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game/factory/boss/assets/confetti_blade.glb"
GOLD, SUN, HONEY, COPPER, BRONZE = "FFB72C", "FFDC77", "E7850D", "BC5112", "672708"
INK, AQUA, ICE = "211731", "0AE7F6", "BCFFFF"
CREAM, CORAL, TEAL, AMBER, VIOLET = "FFE8B3", "FF244A", "09DAD5", "FFA013", "9952FF"


def linear(hexcode, value=1):
    def channel(v):
        c = v / 255
        return value * (c / 12.92 if c <= .04045 else ((c + .055) / 1.055)**2.4)
    return (*map(channel, bytes.fromhex(hexcode)), 1)


def finish(name, metal, rough):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    dye = nodes.new("ShaderNodeVertexColor")
    dye.layer_name = "Dye"
    mat.node_tree.links.new(dye.outputs["Color"], shader.inputs["Base Color"])
    return mat


class Part:
    def __init__(self):
        self.points, self.faces, self.dyes = [], [], []

    def ring(self, points):
        start = len(self.points)
        self.points.extend(tuple(c / 1000 for c in p) for p in points)
        return list(range(start, len(self.points)))

    def face(self, vertices, color, value=1):
        self.faces.append(vertices)
        self.dyes.append(linear(color, value))

    def join(self, a, b, color):
        for i in range(len(a)):
            self.face([a[i-1], a[i], b[i], b[i-1]], color)

    def build(self, name, mat):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.materials.append(mat)
        dye = mesh.color_attributes.new(name="Dye", type="FLOAT_COLOR", domain="CORNER")
        for poly, color in zip(mesh.polygons, self.dyes):
            for i in poly.loop_indices:
                dye.data[i].color = color
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def paper(mat, fan):
    # Station at the ridge, station at the sharpened edge, half-height.
    # Overrun each next crease with a turned-down lip, like a folded ticket.
    stations = [(160, 160, 107), (510, 322, 158), (695, 500, 139),
                (873, 675, 135), (1040, 845, 143), (1210, 1020, 150),
                (1350, 1170, 137), (1480, 1300, 117), (1570, 1430, 100)]
    dyes = [CORAL, AMBER, TEAL, VIOLET, CORAL, CREAM, TEAL, CORAL]
    for i, (a, b) in enumerate(zip(stations, stations[1:])):
        part = Part()
        for side in (-1, 1):
            rows = []
            for t, rise in [(0, -7), (.32, 4), (.94, 9), (1, 6)]:
                ridge, edge, height = [p + (q-p)*t for p, q in zip(a, b)]
                offset = (t-1)*20
                # A solid folded wedge. The outer return is the cutting bevel.
                profile = [(0, 33, 0), (.46, 28, 32), (.82, 9, 0), (1, 1.5, 0)]
                section = [(face*(x + rise*(1-s)), ridge+(edge-ridge)*s+offset-bend, side*height*s)
                           for face in (1, -1) for s, x, bend in (profile if face == 1 else profile[::-1])]
                rows.append(part.ring(section))
            part.face(rows[0], INK)
            part.face(rows[-1], COPPER)
            for j, (lo, hi) in enumerate(zip(rows, rows[1:])):
                for k in range(8):
                    strip = min(k, 6-k)
                    color = dyes[i] if strip in (0, 1) else CREAM
                    if j == 2 and strip in (0, 1):
                        color = SUN
                    value = (.36, 1, .95)[j] * (.58 if strip == 0 else 1)
                    part.face([lo[k], lo[(k+1)%8], hi[(k+1)%8], hi[k]], color, value)
        part.build("Leaf%02d" % i, mat).parent = fan

    point = Part()
    rings = []
    for d, e, h, w in [(1536, 1400, 100, 24), (1615, 1495, 83, 34)]:
        rings.append(point.ring([(w,d,0), (9,e+24,h*.76), (0,e,h), (-9,e+24,h*.76),
                                 (-w,d,0), (-9,e+24,-h*.76), (0,e,-h), (9,e+24,-h*.76)]))
    point.face(rings[0], INK)
    tip = point.ring([(0,1750,0)])[0]
    for k in range(8):
        bevel = k % 4 in (1,2)
        n = (k+1)%8
        point.face([rings[0][k], rings[0][n], rings[1][n], rings[1][k]], CREAM if bevel else AMBER)
        point.face([rings[1][k], rings[1][n], tip], "FFF9E1" if bevel else CREAM)
    point.build("Leaf08", mat).parent = fan


def turn(part, profile, n=24, axle=None):
    """Turn a collar around the blade or a rivet around a transverse axle."""
    prev = None
    for z, r, dye in profile:
        ring = []
        for i in range(n):
            u, v = r*cos(tau*i/n), r*sin(tau*i/n)
            if axle:
                side, d, y = axle
                ring.append((side*z, d+u, y+v))
            else:
                ring.append((u, z, v))
        row = part.ring(ring)
        if prev:
            part.join(prev, row, dye)
        else:
            part.face(row, dye)
        prev = row
    part.face(prev, dye)


def plate(part, outline, x0, x1, color, bevel, inset=.84):
    d = sum(p[0] for p in outline)/len(outline)
    h = sum(p[1] for p in outline)/len(outline)
    def loop(x, s):
        return part.ring([(x, d+(u-d)*s, h+(v-h)*s) for u,v in outline])
    a, b, c = loop(x0, 1), loop(x1*.94, 1), loop(x1, inset)
    part.face(a, color)
    part.join(a, b, BRONZE)
    part.join(b, c, bevel)
    part.face(c, color)


def mechanism(mat, fan):
    body, slide = Part(), Part()
    turn(body, [(32,48,BRONZE), (100,53,COPPER), (119,85,GOLD), (131,87,HONEY),
                (134,79,SUN), (142,79,INK), (147,86,GOLD), (157,86,COPPER),
                (163,78,SUN), (181,67,HONEY)], 32)
    for f in (-1, 1):
        # Tapered brass rails enclosing the ink-dark channel of the slide.
        plate(slide, [(165,-49),(375,-29),(1260,-12),(1540,0),(1260,12),
                     (375,29),(165,49)], f*18, f*46, HONEY, SUN)
        plate(slide, [(210,-23),(420,-13),(1280,0),(420,13),(210,23)], f*44, f*49, INK, GOLD)
        for d in (338, 442, 546, 650):
            plate(slide, [(d-28,0),(d,-7),(d+28,0),(d,7)], f*48, f*51, AQUA, ICE)
        for s in (-1, 1):
            outline = [(150,36),(164,131),(204,198),(297,230),(249,173),(228,88),(299,38)]
            plate(body, [(d,s*y) for d,y in outline], f*1, f*53, COPPER, SUN)
            plate(body, [(d,s*y) for d,y in [(174,75),(186,129),(217,186),(263,212),
                                               (224,158),(212,105)]], f*49, f*56, INK, GOLD)
            for d,y in [(198,126),(216,163)]:
                turn(body, [(54,9,HONEY),(59,9,GOLD),(62,6,SUN)], 10, (f,d,s*y))
        turn(body, [(41,71,BRONZE),(58,71,COPPER),(64,66,SUN),(67,59,HONEY),
                    (68,55,GOLD),(69,51,INK),(70,35,INK),(76,31,GOLD),
                    (78,25,SUN),(83,21,AQUA),(89,10,ICE)], 24, (f,218,0))
        for i in range(10):
            a = tau*i/10
            turn(body, [(67,5,HONEY),(72,4,SUN)], 8, (f,218+44*cos(a),44*sin(a)))
    body.build("Collar", mat)
    slide.build("Slide", mat).parent = fan


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    fan = bpy.data.objects.new("Fan", None)
    bpy.context.collection.objects.link(fan)
    paper(finish("PressedConfetti", .025, .56), fan)
    mechanism(finish("MarigoldBrass", .69, .243), fan)
    path = args.out.resolve()
    path.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_texcoords=False, export_normals=True, export_tangents=False,
                              export_animations=False, export_cameras=False, export_lights=False)
    data = path.read_bytes()
    doc = json.loads(data[20:20+struct.unpack_from("<I", data, 12)[0]])
    tris = sum(doc["accessors"][p["indices"]]["count"]//3
               for m in doc["meshes"] for p in m["primitives"])
    print(path, tris, "triangles,", len(doc["materials"]), "materials")
    assert tris <= 12000 and len(doc["materials"]) <= 4


if __name__ == "__main__":
    main()
