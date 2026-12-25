"""Take the loose shards off the crest of assets/props/rebuild/aurora_glacier_arch.glb.

They stood out through the vault like thorns. The icicles inside stay. The
source is the file in Git before this script ran, so run it once:
Blender --background --factory-startup --python this_file.py -- in.glb out.glb
"""
import sys

import bmesh
import bpy

SOURCE, TARGET = sys.argv[sys.argv.index("--")+1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)
part = bpy.data.objects["RimeVault"]
bm = bmesh.new()
bm.from_mesh(part.data)
group = {}


def top(key):
    while group[key] != key:
        key = group[key]
    return key


def place(vert):
    return tuple(round(c, 3) for c in vert.co)


for face in bm.faces:
    keys = [place(v) for v in face.verts]
    for key in keys:
        group.setdefault(key, key)
    for key in keys[1:]:
        group[top(key)] = top(keys[0])
islands = {}
for face in bm.faces:
    islands.setdefault(top(place(face.verts[0])), []).append(face)
loose = [f for faces in islands.values() if len(faces) < 40 for f in faces]
print("CREST islands", sorted(len(f) for f in islands.values()), "removed", len(loose), "of", len(bm.faces))
bmesh.ops.delete(bm, geom=loose, context="FACES")
bm.to_mesh(part.data)
bm.free()
bpy.ops.export_scene.gltf(filepath=TARGET, export_format="GLB", export_yup=True)
