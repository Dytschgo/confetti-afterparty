"""Offline reconstruction of the packed pile from logical instance records.

Reads the 16-float records exported by the pile's upload audit, with decoded IDs and styles, rebuilds
each piece with the same fan mesh, silhouette, fold, palette and shading math as
game/buried/packed_paper.gdshader, places it in the imported dance-floor room GLBs and renders
matched views with Blender EEVEE. This is offline evidence, not a Godot frame. The room lighting
is approximate. The paper colors are computed per triangle exactly as the unshaded Godot shader
computes them per pixel, using the face normal in place of the interpolated vertex normal.

blender -b --factory-startup --python scripts/blender/packed_pile_render.py -- \
    --records <file.f32> --bench <bench.json> --camera doorway --out <png> [--low] [--label TEXT]

--floor-silhouettes mirrors the opt-in BANK and FLOOR profiles (floor_outline() in the shader and an
unconverted palette). --native-color encodes the shader output the way the native Compatibility
frames display it: Godot shows ALBEDO values directly, so the legacy linearized palette appears
darker there than in a plain Blender emission render.
"""

import argparse
import json
import math
from pathlib import Path
import sys

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
PALETTE = ["#ff526a", "#ffe373", "#4cf2cb", "#ff83d5", "#98eb76", "#79adff", "#ff984b"]
ATLAS_REGIONS = [(82, 265, 484, 172), (744, 160, 372, 357), (112, 731, 411, 420), (665, 784, 525, 308),
                 (808, 216, 248, 248), (808, 216, 248, 248)]
LIGHT = np.array([0.35, 0.86, 0.37]) / np.linalg.norm([0.35, 0.86, 0.37])


def srgb_to_linear(hex_color):
    rgb = np.array([int(hex_color[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def mix_bits(x):
    x = x.astype(np.uint64) & 0xFFFFFFFF
    x ^= x >> 16
    x = (x * 0x7FEB352D) & 0xFFFFFFFF
    x ^= x >> 15
    x = (x * 0x846CA68B) & 0xFFFFFFFF
    x ^= x >> 16
    return x


def rim_square(rim):
    corners = [(1, -1), (1, 1), (-1, 1), (-1, -1)]
    points = [(0.0, 0.0)]
    per_side = rim // 4
    for side in range(4):
        a = np.array(corners[side], float)
        b = np.array(corners[(side + 1) % 4], float)
        for step in range(per_side):
            points.append(tuple(a + (b - a) * step / per_side))
    return np.array(points)


def outline(shape, q, phase):
    """Mirror of outline() in packed_paper.gdshader. q: (n, v, 2), shape/phase: (n,)."""
    shape = shape[:, None]
    phase = phase[:, None]
    angle = np.arctan2(q[..., 1], q[..., 0])
    direction = np.stack([np.cos(angle), np.sin(angle)], -1)
    center = (q ** 2).sum(-1) < 1e-6
    result = np.zeros_like(q)
    strip = q * np.array([1.0, 0.355])
    card = q * np.array([1.0, 0.59])
    torn = q * 0.9 * (1.0 + 0.07 * np.sin(angle * 5.0 + phase))[..., None]
    blob = direction * (0.92 * (1.0 + 0.06 * np.sin(angle * 3.0 + phase)))[..., None]
    scallop = q * (0.86 * (0.80 + 0.20 * np.abs(np.cos(2.0 * angle))))[..., None]
    plus = direction * (0.42 + 0.53 * np.abs(np.cos(2.0 * angle)) ** 1.6)[..., None]
    for index, value in enumerate([strip, torn, blob, card, scallop, plus]):
        mask = shape == index
        if index not in (0, 3):
            value = np.where(center[..., None], 0.0, value)
        result = np.where(mask[..., None], value, result)
    return result


def floor_edge(shape, q):
    """Mirror of floor_edge() in packed_paper.gdshader. shape: (n, 1), q: (n, v, 2)."""
    x_side = np.abs(q[..., 0]) >= np.abs(q[..., 1])
    normal = np.where(x_side[..., None], np.stack([np.sign(q[..., 0]), 0 * q[..., 0]], -1),
                      np.stack([0 * q[..., 1], np.sign(q[..., 1])], -1))
    t = np.where(x_side, q[..., 1], q[..., 0])
    along = np.where(x_side[..., None], np.array([0.0, 1.0]), np.array([1.0, 0.0]))
    s = np.abs(t)
    scoop = 0.34 * np.maximum(0.0, 1.0 - (s / 0.5) ** 2)
    scallop = 0.964 * (normal * (1.0 - scoop)[..., None] + along * t[..., None])
    a = np.clip(s / 0.5, 0, 1)[..., None]
    b = np.clip((s - 0.5) / 0.5, 0, 1)[..., None]
    c = np.where((s <= 0.5)[..., None], (1 - a) * np.array([0.97, 0.0]) + a * np.array([0.90, 0.30]),
                 (1 - b) * np.array([0.90, 0.30]) + b * np.array([0.412, 0.412]))
    plus = normal * c[..., :1] + along * (np.sign(t)[..., None] * c[..., 1:])
    return np.where((shape == 4)[..., None], scallop, plus)


def floor_outline(shape, q, phase):
    """Mirror of floor_outline() in packed_paper.gdshader."""
    shape = shape[:, None]
    phase = phase[:, None]
    angle = np.arctan2(q[..., 1], q[..., 0])
    direction = np.stack([np.cos(angle), np.sin(angle)], -1)
    center = (q ** 2).sum(-1) < 1e-6
    strip = q * np.array([0.931, 0.287])
    card = np.stack([q[..., 0] * 0.85 + q[..., 1] * 0.10, q[..., 1] * 0.24], -1)
    torn = q * np.array([0.88, 0.85]) * (1.0 + 0.04 * np.sin(angle * 5.0 + phase))[..., None]
    disc = direction * (0.905 * (1.0 + 0.03 * np.sin(angle * 3.0 + phase)))[..., None]
    radial = floor_edge(shape, q)
    result = np.zeros_like(q)
    for index, value in enumerate([strip, torn, disc, card, radial, radial]):
        if index not in (0, 3):
            value = np.where(center[..., None], 0.0, value)
        result = np.where((shape == index)[..., None], value, result)
    return result


def build_pieces(records, low, floor=False, native_color=False):
    count = len(records)
    rim = 8 if low else 16
    square = rim_square(rim)
    ids = records[:, 12].round().astype(np.int64)
    packed = records[:, 13].round().astype(np.int64)
    shape = packed // 8
    color = packed - shape * 8
    fold = records[:, 14]
    cover = records[:, 15]
    h = mix_bits(ids * 2654435761 + 40503)
    phase = (h & 1023).astype(float) * (6.2831853 / 1023.0)
    q = np.broadcast_to(square, (count, len(square), 2))
    p = floor_outline(shape, q, phase) if floor else outline(shape, q, phase)
    local = np.stack([p[..., 0], fold[:, None] * np.abs(p[..., 0]), p[..., 1]], -1)
    basis = records[:, [0, 1, 2, 4, 5, 6, 8, 9, 10]].reshape(count, 3, 3)
    origin = records[:, [3, 7, 11]]
    world = np.einsum("nij,nvj->nvi", basis, local) + origin[:, None, :]
    # Godot Y-up to Blender Z-up, matching the glTF importer.
    blender = np.stack([world[..., 0], -world[..., 2], world[..., 1]], -1)
    triangles = np.array([[0, 1 + (i + 1) % rim, 1 + i] for i in range(rim)])
    faces = (np.arange(count)[:, None, None] * len(square) + triangles[None]).reshape(-1, 3)
    # Per-triangle color: palette * brightness * cover darkening * two-sided light.
    brightness = 0.84 + 0.16 * ((h >> 10) & 255).astype(float) / 255.0
    darken = 1.0 + (0.66 - 1.0) * smoothstep(0.0, 14.0, cover)
    if floor:
        palette = np.array([[int(c[i:i + 2], 16) / 255.0 for i in (1, 3, 5)] for c in PALETTE])
    else:
        palette = np.array([srgb_to_linear(c) for c in PALETTE])
    tint = palette[color] * (brightness * darken)[:, None]
    flat = world.reshape(-1, 3)
    a, b, c = flat[faces[:, 0]], flat[faces[:, 1]], flat[faces[:, 2]]
    normal = np.cross(b - a, c - a)
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
    # Two-sided: the visible side faces the camera, so use the larger of the two dot products.
    light = 0.74 + 0.30 * np.abs(normal @ LIGHT)
    face_color = np.repeat(tint, rim, axis=0) * light[:, None]
    if native_color:
        face_color = srgb_to_linear_values(np.clip(face_color, 0.0, 1.0))
    # Atlas UVs, as the shader computes them from the outline.
    region = np.array(ATLAS_REGIONS, float)[np.minimum(shape, 4)] / 1280.0
    uv = np.clip(p * 0.5 + 0.5, 0.0, 1.0) if floor else p * 0.5 + 0.5
    u = region[:, None, 0] + uv[..., 0] * region[:, None, 2]
    v = region[:, None, 1] + uv[..., 1] * region[:, None, 3]
    uvs = np.stack([u, 1.0 - v], -1).reshape(-1, 2)
    return blender.reshape(-1, 3), faces, face_color, uvs


def srgb_to_linear_values(rgb):
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def paper_object(records, low, id_pass=False, floor=False, native_color=False):
    vertices, faces, colors, uvs = build_pieces(records, low, floor, native_color)
    if id_pass:
        # Encode each piece's ID + 1 in 24 bits. Rendered with the Raw transform and no filtering.
        code = records[:, 12].round().astype(np.int64) + 1
        rgb = np.stack([(code >> 16) & 255, (code >> 8) & 255, code & 255], -1) / 255.0
        rim = 8 if low else 16
        colors = np.repeat(rgb, rim, axis=0)
    mesh = bpy.data.meshes.new("PackedPaper")
    mesh.vertices.add(len(vertices))
    mesh.vertices.foreach_set("co", vertices.astype(np.float32).ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(0, faces.size, 3, dtype=np.int32))
    mesh.polygons.foreach_set("loop_total", np.full(len(faces), 3, dtype=np.int32))
    mesh.update()
    attribute = mesh.color_attributes.new("paper", "FLOAT_COLOR", "CORNER")
    loop_colors = np.repeat(np.concatenate([colors, np.ones((len(colors), 1))], 1), 3, axis=0)
    attribute.data.foreach_set("color", loop_colors.astype(np.float32).ravel())
    uv_layer = mesh.uv_layers.new(name="atlas")
    uv_layer.data.foreach_set("uv", uvs[faces.ravel()].astype(np.float32).ravel())
    obj = bpy.data.objects.new("PackedPaper", mesh)
    bpy.context.scene.collection.objects.link(obj)
    material = bpy.data.materials.new("PackedPaper")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    emission = nodes.new("ShaderNodeEmission")
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "paper"
    if low or id_pass:
        links.new(attr.outputs["Color"], emission.inputs["Color"])
    else:
        texture = nodes.new("ShaderNodeTexImage")
        texture.image = bpy.data.images.load(str(ROOT / "assets/art/confetti-pieces.png"))
        texture.interpolation = "Linear"
        uv = nodes.new("ShaderNodeUVMap")
        uv.uv_map = "atlas"
        links.new(uv.outputs["UV"], texture.inputs["Vector"])
        mix_tex = nodes.new("ShaderNodeMix")
        mix_tex.data_type = "RGBA"
        mix_tex.inputs["Factor"].default_value = 0.54
        mix_tex.inputs["A"].default_value = (1, 1, 1, 1)
        links.new(texture.outputs["Color"], mix_tex.inputs["B"])
        multiply = nodes.new("ShaderNodeMix")
        multiply.data_type = "RGBA"
        multiply.blend_type = "MULTIPLY"
        multiply.inputs["Factor"].default_value = 1.0
        links.new(attr.outputs["Color"], multiply.inputs["A"])
        links.new(mix_tex.outputs["Result"], multiply.inputs["B"])
        links.new(multiply.outputs["Result"], emission.inputs["Color"])
    links.new(emission.outputs["Emission"], out.inputs["Surface"])
    obj.data.materials.append(material)
    return obj


def import_room():
    placements = [("assets/floors/dance-floor.glb", (0, 0, 0), 0), ("assets/architecture/dance-walls.glb", (0, 0, 0), 0),
                  ("assets/props/dance-stage.glb", (0, 0, -9.91), 0),
                  ("assets/props/stage-speaker.glb", (-6.25, 0, -9.8), 0.12), ("assets/props/stage-speaker.glb", (6.08, 0, -9.8), -0.12),
                  ("assets/props/stage-fan.glb", (6.8, 0, -8.6), 0)]
    for z in (-5.7, 0.3, 5.0):
        placements.append(("assets/props/booth-furniture.glb", (10.63, 0, z), 0))
    for path, at, yaw in placements:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(ROOT / path))
        roots = [o for o in set(bpy.data.objects) - before if o.parent is None]
        for obj in roots:
            obj.location = (at[0], -at[2], at[1])
            obj.rotation_euler[2] += yaw
    # Ceiling slab and side wall boxes from game/venue.gd.
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 5.4))
    ceiling = bpy.context.object
    ceiling.scale = (25, 22, 0.25)
    dark = bpy.data.materials.new("Ink")
    dark.diffuse_color = (0.009, 0.037, 0.045, 1)
    dark.use_nodes = True
    dark.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.009, 0.037, 0.045, 1)
    ceiling.data.materials.append(dark)


def light_room():
    world = bpy.data.worlds.new("Club")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.11, 0.09, 0.08, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    bpy.context.scene.world = world
    for x in (-8, -3, 3, 8):
        for y in (-5.2, 0.0, 5.2):
            data = bpy.data.lights.new("Work", "AREA")
            data.energy = 260
            data.size = 1.6
            data.color = (1.0, 0.94, 0.86)
            obj = bpy.data.objects.new("Work", data)
            obj.location = (x, y, 5.1)
            bpy.context.scene.collection.objects.link(obj)


def place_camera(pose):
    position, yaw, pitch = pose["position"], pose["yaw"], pose["pitch"]
    # Godot Basis.from_euler(YXZ): R = Ry(yaw) * Rx(pitch). Map to Blender with C = (x, -z, y).
    cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    conversion = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]])
    rotation = conversion @ ry @ rx
    data = bpy.data.cameras.new("Eye")
    data.sensor_fit = "VERTICAL"
    data.angle_y = math.radians(pose["fov_v"])
    data.clip_start = 0.05
    data.clip_end = 80
    camera = bpy.data.objects.new("Eye", data)
    import mathutils
    matrix = mathutils.Matrix.Identity(4)
    for i in range(3):
        for j in range(3):
            matrix[i][j] = rotation[i, j]
    matrix[0][3], matrix[1][3], matrix[2][3] = position[0], -position[2], position[1]
    camera.matrix_world = matrix
    bpy.context.scene.collection.objects.link(camera)
    bpy.context.scene.camera = camera


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--records", required=True)
    parser.add_argument("--bench")
    parser.add_argument("--camera", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--low", action="store_true")
    parser.add_argument("--id-pass", action="store_true")
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--height", type=int, default=720)
    parser.add_argument("--floor-silhouettes", action="store_true")
    parser.add_argument("--native-color", action="store_true")
    parser.add_argument("--cameras", help="JSON file with a 'cameras' map, in place of --bench")
    args = parser.parse_args(argv)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = args.width
    scene.render.resolution_y = args.height
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.eevee.taa_render_samples = 16
    records = np.fromfile(args.records, dtype="<f4").reshape(-1, 16)
    if args.id_pass:
        scene.view_settings.view_transform = "Raw"
        scene.render.dither_intensity = 0.0
        scene.render.filter_size = 0.0
        scene.eevee.taa_render_samples = 1
        world = bpy.data.worlds.new("Black")
        world.use_nodes = True
        world.node_tree.nodes["Background"].inputs["Color"].default_value = (0, 0, 0, 1)
        scene.world = world
        # The floor still hides nothing below it. Room walls never sit between the eye and the pile.
    else:
        import_room()
        light_room()
    paper_object(records, args.low, args.id_pass, args.floor_silhouettes, args.native_color)
    poses = json.loads(Path(args.cameras or args.bench).read_text())["cameras"]
    place_camera(poses[args.camera])
    scene.render.filepath = args.out
    bpy.ops.render.render(write_still=True)
    print("RENDERED", args.out, len(records), "pieces")


main()
