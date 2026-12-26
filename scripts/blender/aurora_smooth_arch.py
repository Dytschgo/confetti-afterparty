"""Finish the ice in hero_foundry_orbital_express_aurora_w2.py -- glacier.

The generator calls both steps before export. The standalone command below
only rounds the original faceted GLB, for reproducing the earlier treatment.
Do not run it again on the finished arch.
Blender --background --factory-startup --python this_file.py -- in.glb out.glb
"""
import sys
from math import radians

import bmesh
import bpy


def round_ice(part, ease, sharp=62):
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
    print("ARCH", part.name, before, "->", len(bm.faces), "vertices", len(bm.verts))
    bm.to_mesh(part.data)
    bm.free()


def blend_shoulders(piers, vault, spring):
    """Round the two shared rims as one surface, keeping separate game meshes."""
    bm = bmesh.new()
    bm.from_mesh(piers.data)
    bm.from_mesh(vault.data)
    rim = [v for v in bm.verts if abs(v.co.z-spring) < .001]
    twins = bmesh.ops.find_doubles(bm, verts=rim, dist=.001)["targetmap"]
    assert twins and len(twins)*2 == len(rim), "unmatched vault or pier edge"
    # Remember each original vertex before welding the temporary copy.
    sources = [twins.get(v, v) for v in bm.verts]
    seam = list(set(twins.values()))
    bmesh.ops.weld_verts(bm, targetmap=twins)
    assert all(v.is_manifold for v in seam)
    for _ in range(4):
        bmesh.ops.smooth_vert(bm, verts=seam, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=False)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    offset = 0
    for part in (piers, vault):
        mesh = part.data
        normals = {}
        for vertex in mesh.vertices:
            welded = sources[offset+vertex.index]
            if welded in seam:
                vertex.co = welded.co
                normals[vertex.index] = welded.normal.copy()
        mesh.update()
        mesh.normals_split_custom_set([normals.get(loop.vertex_index, (0, 0, 0)) for loop in mesh.loops])
        offset += len(mesh.vertices)
    bm.free()


if __name__ == "__main__":
    source, target = sys.argv[sys.argv.index("--")+1:][:2]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=source)
    round_ice(bpy.data.objects["BlueIcePiers"], 5)
    round_ice(bpy.data.objects["RimeVault"], 4)
    bpy.ops.export_scene.gltf(filepath=target, export_format="GLB", export_yup=True)
