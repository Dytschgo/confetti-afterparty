"""Mesh construction helpers for the offline prop exporter."""

from math import cos, sin, tau

import bpy
from mathutils import Vector


def point(value):
    x, y, z = value
    return Vector((x, -z, y))


def material(name, rgb, metallic, roughness, emission=0):
    def linear(channel):
        value = channel / 255
        return value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4

    color = (*map(linear, bytes.fromhex(rgb)), 1.0)
    result = bpy.data.materials.new(name)
    result.diffuse_color = color
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Emission Color"].default_value = color
    shader.inputs["Emission Strength"].default_value = emission
    return result


def active(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def bevel(obj, width):
    if width <= 0:
        return
    active(obj)
    edges = obj.modifiers.new("Rounded edges", "BEVEL")
    edges.width = width
    edges.segments = 2
    edges.harden_normals = True
    bpy.ops.object.modifier_apply(modifier=edges.name)


def box(name, center, size, finish, rounding=0.02, direction=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=point(center))
    obj = bpy.context.object
    obj.name = name
    obj.scale = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bevel(obj, rounding)
    if direction is not None:
        obj.rotation_euler = Vector((0, 0, 1)).rotation_difference(point(direction)).to_euler()
    obj.data.materials.append(finish)
    return obj


def beam(name, start, end, width, depth, finish):
    start, end = Vector(start), Vector(end)
    return box(name, (start + end) / 2, (width, (end - start).length, depth), finish,
               min(width, depth) * 0.18, end - start)


def mesh(name, vertices, faces, finish, smooth=False):
    geometry = bpy.data.meshes.new(name)
    geometry.from_pydata([point(v) for v in vertices], [], faces)
    geometry.update()
    geometry.materials.append(finish)
    for face in geometry.polygons:
        face.use_smooth = smooth
    obj = bpy.data.objects.new(name, geometry)
    bpy.context.collection.objects.link(obj)
    return obj


def lathe(name, center, axis, profile, finish, segments=32):
    """Sweep (radius, depth) around an axis. Profile must close counterclockwise."""
    center, axis = Vector(center), Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    vertices = [center + axis * height + radius * (u * cos(i * tau / segments) + v * sin(i * tau / segments))
                for radius, height in profile for i in range(segments)]
    faces = []
    for row in range(len(profile)):
        start = row * segments
        next_row = (row + 1) % len(profile) * segments
        for i in range(segments):
            j = (i + 1) % segments
            faces.append((start + i, start + j, next_row + j, next_row + i))
    return mesh(name, vertices, faces, finish, smooth=True)


def tube_ring(name, center, axis, radius, wire, finish, segments=40, sides=6):
    profile = [(radius + wire * cos(i * tau / sides), wire * sin(i * tau / sides)) for i in range(sides)]
    return lathe(name, center, axis, profile, finish, segments)


def cylinder(name, center, axis, radius, depth, finish, segments=20, rounded=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments, radius=radius, depth=depth, location=point(center))
    obj = bpy.context.object
    obj.name = name
    for face in obj.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    if rounded:
        bevel(obj, min(radius, depth) * 0.16)
    obj.rotation_euler = Vector((0, 0, 1)).rotation_difference(point(axis)).to_euler()
    obj.data.materials.append(finish)
    return obj


def merge(name, parts, origin=(0, 0, 0)):
    active(parts[0])
    for part in parts[1:]:
        part.select_set(True)
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.context.scene.cursor.location = point(origin)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return obj
