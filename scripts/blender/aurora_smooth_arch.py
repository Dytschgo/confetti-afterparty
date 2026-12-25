"""Round the cuts of assets/props/rebuild/aurora_glacier_arch.glb.

The piers and the vault were cut in hard triangles, which read as a crumpled
sheet from nearby. This welds them, eases the short edges and shades the ice
smooth, except along real breaks. It adds no triangle. The source is the
file in Git before this script ran, so run it once:
Blender --background --factory-startup --python this_file.py -- in.glb out.glb
"""
import sys
from math import radians

import bmesh
import bpy

SOURCE, TARGET = sys.argv[sys.argv.index("--")+1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)
for name, ease, sharp in (("BlueIcePiers", 5, 62), ("RimeVault", 4, 62)):
    part = bpy.data.objects[name]
    bm = bmesh.new()
    bm.from_mesh(part.data)
    before = len(bm.faces)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.004)
    # Feet and crown stay where the floor survey and the snow line expect them.
    low = min(v.co.z for v in bm.verts)
    free = [v for v in bm.verts if v.co.z > low+.25 and not v.is_boundary]
    for _ in range(ease):
        bmesh.ops.smooth_vert(bm, verts=free, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < radians(sharp)
    print("ARCH", name, before, "->", len(bm.faces), "vertices", len(bm.verts))
    bm.to_mesh(part.data)
    bm.free()
bpy.ops.export_scene.gltf(filepath=TARGET, export_format="GLB", export_yup=True)
