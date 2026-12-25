"""Build the Confetti Works cableway support in metres with Blender 5.3."""
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "game/factory/valley/assets/valley_pylon.glb"
SHAFT_BASE = 1.65
CROWN_BASE = 20.0
TAU = 2 * pi


def material(name, rgb, metallic=0.0, roughness=0.48, emission=0.0):
    channels = [int(rgb[n:n + 2], 16) / 255 for n in (0, 2, 4)]
    color = tuple((v + 0.055) ** 2.4 / 1.055 ** 2.4 if v > 0.04045 else v / 12.92 for v in channels) + (1.0,)
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color
    mat.use_nodes = True
    surface = mat.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = color
    surface.inputs["Metallic"].default_value = metallic
    surface.inputs["Roughness"].default_value = roughness
    surface.inputs["Emission Color"].default_value = color
    surface.inputs["Emission Strength"].default_value = emission
    return mat


def group(name, height=0.0):
    empty = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(empty)
    empty.location.z = height
    return empty


def finish(obj, name, mat, parent, bevel=0.0):
    obj.name = name
    obj.parent = parent
    obj.data.materials.append(mat)
    if bevel > 0:
        edge = obj.modifiers.new("Cast edges", "BEVEL")
        edge.width = bevel
        edge.segments = 2
        normals = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        normals.keep_sharp = True
    return obj


def block(name, point, dimensions, mat, parent, bevel=0.025):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=point)
    obj = bpy.context.object
    obj.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, name, mat, parent, bevel)


def cylinder(name, point, radius, depth, mat, parent, vertices=16, axis=None, bevel=0.015):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=point)
    obj = bpy.context.object
    if axis is not None:
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = Vector(axis).to_track_quat("Z", "Y")
    else:
        obj.rotation_euler.z = pi / vertices
    return finish(obj, name, mat, parent, bevel)


def beam(name, start, end, width, depth, mat, parent):
    first, last = Vector(start), Vector(end)
    vector = last - first
    obj = block(name, (first + last) / 2, (width, depth, vector.length), mat, parent, 0.014)
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = vector.to_track_quat("Z", "Y")
    return obj


def torus(name, point, radius, tube, mat, parent):
    bpy.ops.mesh.primitive_torus_add(major_segments=32, minor_segments=8, location=point,
                                     rotation=(pi / 2, 0, 0), major_radius=radius, minor_radius=tube)
    obj = finish(bpy.context.object, name, mat, parent)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def masonry(parent, stone, mortar, cap, iron):
    cylinder("Buried footing", (0, 0, 0.02), 2.17, 0.47, stone[0], parent, 8)
    cylinder("Plinth mortar", (0, 0, 0.77), 1.91, 1.17, mortar, parent, 8)
    for course in range(3):
        height = 0.36 + 0.36 * course
        for face in range(8):
            angle = face * TAU / 8
            for brick in range(2):
                center = (brick - 0.5) * 0.72 + (0.07 if course % 2 else -0.07)
                x = 1.79 * cos(angle) - center * sin(angle)
                y = 1.79 * sin(angle) + center * cos(angle)
                obj = block("Dressed granite", (x, y, height), (0.23, 0.70, 0.346),
                            stone[(face + brick * 2 + course) % len(stone)], parent, 0.044)
                obj.rotation_euler.z = angle
    cylinder("Beveled coping", (0, 0, 1.35), 2.03, 0.27, cap, parent, 8, bevel=0.062)
    cylinder("Anchor bed", (0, 0, 1.53), 1.47, 0.18, stone[0], parent, 8)
    for x in (-1.02, 1.02):
        for y in (-1.02, 1.02):
            block("Anchor shoe", (x, y, 1.61), (0.52, 0.52, 0.16), iron, parent)
            for dx, dy in ((-0.16, -0.16), (0.16, 0.16)):
                cylinder("Anchor bolt", (x + dx, y + dy, 1.715), 0.05, 0.10, cap, parent, 8)


def lattice(parent, iron, teal, brass):
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    levels = [0.0, 3.55, 7.25, 10.95, 14.65, CROWN_BASE - SHAFT_BASE]
    widths = [1.02, 0.88, 0.73, 0.62, 0.53, 0.47]
    for level, (height, radius) in enumerate(zip(levels, widths)):
        for i, (x, y) in enumerate(corners):
            nx, ny = corners[(i + 1) % len(corners)]
            low = (x * radius, y * radius, height)
            opposite = (nx * radius, ny * radius, height)
            beam("Riveted ledger", low, opposite, 0.16, 0.18, teal, parent)
            block("Ledger splice", low, (0.40, 0.40, 0.41), iron, parent, 0.035)
            for dx, dy in ((x * 0.208, 0.0), (0.0, y * 0.208)):
                for dz in (-0.105, 0.105):
                    cylinder("Splice rivet", (low[0] + dx, low[1] + dy, height + dz),
                             0.046, 0.046, brass, parent, 8, (dx, dy, 0))
            if level == len(levels) - 1:
                continue
            next_height = levels[level + 1]
            next_radius = widths[level + 1]
            high = (x * next_radius, y * next_radius, next_height)
            far = (nx * next_radius, ny * next_radius, next_height)
            beam("Tapered corner angle", low, high, 0.23, 0.24, iron, parent)
            beam("Teal diagonal brace", low, far, 0.125, 0.15, teal, parent)
            # Bring the return brace just inside the main face at its crossing.
            beam("Return diagonal brace", (opposite[0] * 0.93, opposite[1] * 0.93, height),
                 (high[0] * 0.93, high[1] * 0.93, next_height), 0.11, 0.12, iron, parent)


def crown(parent, iron, teal, brass, steel, lantern):
    block("Crossarm saddle", (0, 0, 0.09), (1.13, 1.21, 0.34), iron, parent)
    block("Brass crossarm", (0, 0, 0.36), (0.52, 3.24, 0.32), brass, parent, 0.074)
    block("Recessed teal web", (0, 0, 0.37), (0.553, 2.86, 0.119), teal, parent)
    for sign in (-1, 1):
        beam("Crossarm knee", (0, 0.37 * sign, -0.68), (0, 1.42 * sign, 0.27),
             0.16, 0.16, brass, parent)
        point = (0, sign, 0.50)
        cylinder("Steel axle", point, 0.165, 0.64, steel, parent, 24, (0, 1, 0))
        torus("Cable groove", point, 0.581, 0.043, iron, parent)
        for lip in (-0.09, 0.09):
            torus("Steel sheave flange", (0, sign + lip, 0.50), 0.634, 0.045, steel, parent)
        for spoke in range(8):
            angle = spoke * TAU / 8
            tip = (0.61 * cos(angle), sign, 0.50 + 0.61 * sin(angle))
            beam("Cast pulley spoke", point, tip, 0.080, 0.11, brass, parent)
        for x in (-0.28, 0.28):
            block("Crossarm end plate", (x, 1.54 * sign, 0.36), (0.13, 0.21, 0.42), brass, parent)
            cylinder("Crossarm end rivet", (x * 1.24, 1.54 * sign, 0.36),
                     0.05, 0.046, steel, parent, 8, (1, 0, 0))
    cylinder("Lantern collar", (0, 0, 0.75), 0.26, 0.41, iron, parent, 12)
    cylinder("Prismatic amber glass", (0, 0, 1.10), 0.21, 0.35, lantern, parent, 8, bevel=0.027)
    for i in range(8):
        angle = i * TAU / 8 + pi / 8
        x, y = 0.216 * cos(angle), 0.216 * sin(angle)
        beam("Lantern astragal", (x, y, 0.91), (x, y, 1.29), 0.029, 0.029, brass, parent)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.32, radius2=0.081, depth=0.23,
                                    location=(0, 0, 1.39), rotation=(0, 0, pi / 8))
    finish(bpy.context.object, "Lantern roof", iron, parent, 0.022)
    cylinder("Lantern finial", (0, 0, 1.54), 0.081, 0.17, brass, parent, 12)


def batch(parent):
    # Keep one object per material and the two independent mounting pivots.
    groups = {}
    for child in parent.children:
        groups.setdefault(child.data.materials[0].name, []).append(child)
    for name, objects in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.object.convert(target="MESH")
            obj.select_set(False)
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        objects[0].name = name


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    granite = [material(f"Granite {i + 1}", shade, roughness=0.85)
               for i, shade in enumerate(("8b837f", "a29a8f", "756d6c", "9c8b7c"))]
    mortar = material("Recessed mortar", "4c4446", roughness=0.91)
    cap = material("Hewn capstone", "b0a498", roughness=0.74)
    iron = material("Graphite cast iron", "454e58", 0.58, 0.47)
    teal = material("Oxidized blue-green enamel", "237c80", 0.36, 0.39)
    brass = material("Weathered brass", "bc8a4d", 0.64, 0.37)
    steel = material("Machined steel", "88999e", 0.73, 0.32)
    lantern = material("Lit amber glass", "ffc064", 0.1, 0.23, 2.0)
    base = group("PylonPlinth")
    shaft = group("PylonShaft", SHAFT_BASE)
    head = group("PylonCrown", CROWN_BASE)
    masonry(base, granite, mortar, cap, iron)
    lattice(shaft, iron, teal, brass)
    crown(head, iron, teal, brass, steel, lantern)
    for assembly in (base, shaft, head):
        batch(assembly)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", export_materials="EXPORT")
    assert OUTPUT.stat().st_size > 1024


if __name__ == "__main__":
    main()
