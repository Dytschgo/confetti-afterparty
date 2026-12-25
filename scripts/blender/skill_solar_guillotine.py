"""Build the Solar Guillotine VFX kit. Blender Z becomes glTF Y. All pivots at origin."""
import json
import struct
from time import perf_counter
from pathlib import Path
from math import cos, sin, tau, pi
import bpy
import bmesh
from mathutils import Vector

import numpy as np

SIZE = 1024
BULLION = (.96, .78, .38)
SATIN = (.96, .72, .30)
ANTIQUE = (.38, .24, .08)


def configure_cycles():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.view_settings.view_transform = 'AgX'
    scene.world = bpy.data.worlds.new('Bake World')
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.cycles.device = 'CPU'
    prefs = bpy.context.preferences.addons['cycles'].preferences
    for backend in ('OPTIX', 'CUDA'):
        try:
            prefs.compute_device_type = backend
            prefs.refresh_devices()
        except (TypeError, RuntimeError):
            continue
        gpus = [d for d in prefs.devices if d.type == backend]
        if gpus:
            device = next((d for d in gpus if '5070 Ti' in d.name), gpus[0])
            for d in prefs.devices:
                d.use = d.id == device.id and d.type == backend
            scene.cycles.device = 'GPU'
            print('Cycles', backend, device.name, flush=True)
            return


def bake_ao(target, distance):
    scene = bpy.context.scene
    scene.world.light_settings.distance = distance
    start = perf_counter()
    try:
        bpy.ops.object.bake(type='AO', target=target, margin=2, margin_type='EXTEND')
    except RuntimeError:
        if scene.cycles.device == 'CPU':
            raise
        scene.cycles.device = 'CPU'
        bpy.ops.object.bake(type='AO', target=target, margin=2, margin_type='EXTEND')
    print('Cycles AO', target, scene.cycles.device, scene.cycles.samples, 'samples',
          round(perf_counter()-start, 3), 'seconds', flush=True)


def relief_ao(reliefs):
    """Trace the same periodic height fields that drive the tangent normals."""
    pad = 12
    size = len(reliefs[0])
    width = size+2*pad
    height = width*len(reliefs)
    # A wrapped border wider than the ray distance keeps the tiles independent.
    heights = np.vstack([np.pad(h, pad, mode='wrap') for h in reliefs])
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=width, y_subdivisions=height, size=width)
    obj = bpy.context.object
    mesh = obj.data
    coords = np.empty((len(mesh.vertices), 3), np.float32)
    mesh.vertices.foreach_get('co', coords.ravel())
    coords[:, 1] *= height/width
    # Convert texel-centred samples to grid corners, two height units per normal step.
    h = np.pad(heights, 1, mode='edge')
    coords[:, 2] = (.5*(h[:-1,:-1]+h[1:,:-1]+h[:-1,1:]+h[1:,1:])).ravel()
    mesh.vertices.foreach_set('co', coords.ravel())
    mesh.update()
    image = bpy.data.images.new('Relief AO', width, height, float_buffer=True, is_data=True)
    mat = bpy.data.materials.new('Relief bake')
    mesh.materials.append(mat)
    nodes = mat.node_tree.nodes
    nodes.active = nodes.new('ShaderNodeTexImage')
    nodes.active.image = image
    bake_ao('IMAGE_TEXTURES', 9)
    pixels = np.empty((height, width, 4), np.float32)
    image.pixels.foreach_get(pixels.ravel())
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)
    bpy.data.materials.remove(mat)
    bpy.data.images.remove(image)
    ao = pixels[:, :, 0].reshape(-1, width, width)[:, pad:-pad, pad:-pad]
    assert np.isfinite(ao).all() and np.all(np.ptp(ao, axis=(1,2)) > .1)
    # Denoise within each periodic tile, preserving narrow engraved lines.
    for axis in (1, 2):
        ao = .6*ao + .2*(np.roll(ao, 1, axis)+np.roll(ao, -1, axis))
    return ao


def contact_patina(objects):
    """Trace each animated assembly in isolation, once per shared mesh."""
    unique = {obj.data: obj for obj in objects}
    for obj in objects:
        obj.hide_render = obj != unique[obj.data]
    for i, (mesh, obj) in enumerate(unique.items()):
        obj.location.x = 10*i
        obj.select_set(True)
        mesh.color_attributes.new(name='Contact', type='FLOAT_COLOR', domain='CORNER')
    bpy.context.view_layer.objects.active = next(iter(unique.values()))
    bake_ao('VERTEX_COLORS', .095)
    for obj in objects:
        obj.location.x = 0
        obj.hide_render = False
    for mesh in unique:
        layer = mesh.color_attributes['Contact']
        rgba = np.empty((len(mesh.loops), 4), np.float32)
        layer.data.foreach_get('color', rgba.ravel())
        assert np.isfinite(rgba).all() and np.ptp(rgba[:, 0]) > .1, mesh.name
        mesh.color_attributes.remove(layer)
        # Average only corners sharing a position and split normal. This preserves
        # hard chamfers without introducing new vertex splits into the glTF.
        normals = np.empty((len(mesh.loops), 3), np.float32)
        mesh.corner_normals.foreach_get('vector', normals.ravel())
        ids = np.empty(len(mesh.loops), np.int32)
        mesh.loops.foreach_get('vertex_index', ids)
        _, groups = np.unique(np.column_stack((ids, normals)), axis=0, return_inverse=True)
        groups = groups.ravel()
        ao = (np.bincount(groups, rgba[:, 0])/np.bincount(groups))[groups]
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bend = np.zeros(len(mesh.vertices))
        for edge in bm.edges:
            angle = edge.calc_face_angle_signed(0.0)
            for v in edge.verts:
                if abs(angle) > abs(bend[v.index]):
                    bend[v.index] = angle
        bm.free()
        wear = np.clip(bend[ids]/1.2, -1, 1)
        # Reserve the warm, dark tint for deep contacts. Convex shoulders
        # return to the full linear base colour even under partial occlusion.
        shadow = np.clip((.85-ao-.16*wear)/.72, 0, 1)**2
        rgba[:, :3] = 1 - shadow[:, None]*(1-np.divide(ANTIQUE, BULLION))
        rgba[:, 3] = 1
        tint = mesh.color_attributes.new(name='Patina', type='BYTE_COLOR', domain='CORNER')
        tint.data.foreach_set('color', rgba.ravel())


def image(name, rgb, data=False):
    im = bpy.data.images.new(name, width=SIZE, height=SIZE, alpha=False)
    im.colorspace_settings.name = 'Non-Color' if data else 'sRGB'
    pixels = np.ones((SIZE, SIZE, 4), np.float32)
    pixels[:, :, :3] = np.clip(rgb, 0, 1)
    im.pixels.foreach_set(pixels.ravel())
    im.pack()
    return im


def surface_maps(prefix, glyph_distance=None):
    """Periodic guilloche, hand-peened glass and backlit cloisonne. No sidecar files."""
    configure_cycles()
    chrono = prefix == 'Chrono'
    y, x = (np.indices((SIZE, SIZE), dtype=np.float32) + .5) / SIZE
    rng = np.random.default_rng({'Chrono': 7351, 'Solar': 734, 'Relic': 1938}[prefix])
    # Long strokes along U with short, overlapping finer scratches. Both
    # slopes and specular width follow the very same grain, including at seams.
    brush = rng.standard_normal(x.shape, dtype=np.float32)
    for step in (1, 2, 4, 8, 16, 32):
        brush = (brush + np.roll(brush, step, axis=1)) * .7071
    brush = np.clip(.42*brush + .78*rng.standard_normal((SIZE, 1), dtype=np.float32)
                    + .3*np.sin(tau*(173*y + 2*x)), -2, 2)

    # Periodic Voronoi basins. Neighbouring cells share a narrow burnished ridge.
    count = 32
    px, py = x*count, y*count
    ix, iy = px.astype(int), py.astype(int)
    seeds = rng.uniform(.15, .85, (2, count, count//4)).astype(np.float32)
    pits = np.ones_like(x)
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            dx, dy = seeds[:, (iy+j) % count, (ix+i) % (count//4)]
            pits = np.minimum(pits, (px-ix-i-dx)**2 + (py-iy-j-dy)**2)

    def line(d, width=.004):
        return np.clip(1.5-abs(d)/width, 0, 1)

    u, v = abs(x % .25 - .125), abs(y % .25 - .125)
    if glyph_distance is not None:
        mark = line(u-.079, .003)
        tracery = line(v-.057-.016*np.cos(8*tau*x), .0025)
        vein = line(u+v-.081, .005)
    elif chrono:
        radius = np.hypot(u, v)
        lobes = np.cos(12*np.arctan2(v, u))
        mark = np.maximum(line(radius-.071-.009*lobes), line(radius-.034))
        tracery = line(v-.057-.042*np.cos(8*tau*x), .0026)
        vein = line(radius-.052-.007*lobes, .005)
    else:
        mark = np.maximum(line(u+v-.097), line(u+v-.068))
        tracery = line(v-.014-.15*np.floor(32*u)/4, .003)
        vein = line(u+v-.081, .005)
    channel = np.maximum.reduce([mark, tracery*.68, line(v-.111, .003)])
    light = np.maximum(vein, line(u, .003)*(v < .046))

    # Lift a narrow lip on either side of each incision. A periodic fourfold
    # motif lets us average independent Cycles samples on repeated ornaments.
    lip = 4*channel*(1-channel)
    chasing = .23*lip - 1.24*channel
    reliefs = {
        'Brushed': chasing + .032*brush,
        'Peened': -2.1*pits - .92*channel,
        'Prism': .075*np.sin(32*tau*(x+y)) - .61*channel,
    }
    if glyph_distance is not None:
        distance = glyph_distance(x, y)
        cut = np.clip((.085-distance)*22, 0, 1)
        reliefs['Runes'] = -4.4*cut
    occlusion = relief_ao(list(reliefs.values()))
    maps = {}
    for (kind, relief), ao in zip(reliefs.items(), occlusion):
        if kind in ('Peened', 'Prism'):
            ao = np.tile(ao.reshape(SIZE, 4, -1).mean(axis=1), (1, 4))
        dx = np.roll(relief, 1, 1) - np.roll(relief, -1, 1)
        dy = np.roll(relief, 1, 0) - np.roll(relief, -1, 0)
        normal = np.stack((dx, dy, np.ones_like(x)), axis=-1)
        normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        # Signed curvature of the cuts, independent of the tiny tool marks.
        form = chasing if kind == 'Brushed' else relief
        ridge = np.clip(4*form - sum(np.roll(form, step, axis)
                                     for step in (-1, 1) for axis in (0, 1)), -1, 1)
        cavity = .16 + .84*ao**4.8
        if kind == 'Brushed':
            recess = channel*np.clip((.91-ao)*7.5, 0, 1)**2
            polish = np.clip(.978+.008*brush+.06*lip+.055*ridge, .91, 1)
            # Base colour factors are linear. Pack the relative tint in sRGB.
            tint = polish[..., None]*(1-recess[..., None]) + recess[..., None]*np.divide(ANTIQUE, BULLION)
            color = 1.055*tint**(1/2.4)-.055
            rough = np.clip(.169+.018*brush-.044*lip-.039*ridge, .105, .215)
            rough = rough*(1-channel) + channel*(.39+.125*(1-cavity))
            metal = .982-.067*channel
        elif kind == 'Peened':
            color = (.97-.25*pits-.18*channel+.05*ridge)[..., None]
            rough = .19+.18*pits+.14*channel
            metal = .49-.16*channel
        elif kind == 'Prism':
            color = (.89+.11*light-.25*channel)[..., None]
            rough = .13+.17*channel
            metal = .16+.09*channel
        else:
            color = (.94-.34*cut)[..., None]
            rough = .21+.26*cut
            metal = .48-.15*cut
        name = prefix+' '+kind
        orm = np.stack((np.round(cavity*63)/63, np.round(rough*127)/127, metal), axis=-1)
        maps[kind] = (
            image(name+' patina', color),
            image(name+' ORM', orm, True),
            image(name+' intaglio', .5+.5*normal, True))
    maps['light'] = image(prefix+' fire', (.79+.21*light-.48*channel)[..., None])
    if glyph_distance is not None:
        ink = np.clip((.059-distance)*96, 0, 1)
        halo = np.exp(-distance*14)
        fire = np.where((abs(y-.5)<1/6)[..., None], [1,.50,.085], [.035,.88,1])
        maps['glyph'] = image('Oracular fire', fire*(.8*ink+.29*halo)[..., None])
    return maps


def finish(maps, name, rgb, kind, glow=0, *, material=None):
    mat = material if material is not None else bpy.data.materials.new(name)
    mat.name = name
    nodes, link = mat.node_tree.nodes, mat.node_tree.links.new
    bsdf = nodes['Principled BSDF'].inputs
    color, orm, normal = maps[kind]

    def texture(im, y):
        node = nodes.new('ShaderNodeTexImage')
        node.location = (-1050, y)
        node.image = im
        return node.outputs['Color']

    def tint(im, socket, y):
        mix = nodes.new('ShaderNodeMix')
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs[0].default_value = 1
        mix.inputs[7].default_value = (*rgb, 1)
        mix.location = (-620, y)
        link(texture(im, y), mix.inputs[6])
        link(mix.outputs[2], bsdf[socket])

    tint(color, 'Base Color', 540)
    split = nodes.new('ShaderNodeSeparateColor')
    split.location = (-620, 140)
    link(texture(orm, 140), split.inputs[0])
    group_name = 'glTF Material Output'
    group = bpy.data.node_groups.get(group_name)
    if group is None:
        group = bpy.data.node_groups.new(group_name, 'ShaderNodeTree')
        group.interface.new_socket(name='Occlusion', in_out='INPUT', socket_type='NodeSocketFloat')
    output = nodes.new('ShaderNodeGroup')
    output.name = group_name
    output.node_tree = group
    output.location = (-350, 330)
    link(split.outputs['Red'], output.inputs['Occlusion'])
    link(split.outputs['Green'], bsdf['Roughness'])
    link(split.outputs['Blue'], bsdf['Metallic'])
    bump = nodes.new('ShaderNodeNormalMap')
    bump.location = (-620, -210)
    link(texture(normal, -210), bump.inputs['Color'])
    link(bump.outputs[0], bsdf['Normal'])
    if kind == 'Runes':
        link(texture(maps['glyph'], -600), bsdf['Emission Color'])
    elif kind == 'Prism':
        tint(maps['light'], 'Emission Color', -600)
        bsdf['IOR'].default_value = 1.67
    else:
        bsdf['Emission Color'].default_value = (*rgb, 1)
    bsdf['Emission Strength'].default_value = glow
    return mat


def prepare_mesh(mesh, crystal_start):
    # Preserve the table cuts on gems while smoothing curved metal between bevels.
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    assert all(e.is_manifold for e in bm.edges)
    for e in bm.edges:
        crystal = any(f.material_index >= crystal_start for f in e.link_faces)
        e.smooth = e.calc_face_angle() < (.24 if crystal else .69)
    for f in bm.faces:
        f.smooth = True
    # MikkTSpace needs triangles or quads for the tangent export.
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(mesh)
    bm.free()
    assert not mesh.validate()
    mesh.update()
    box_uv(mesh)


def box_uv(mesh):
    # World-aligned projection keeps engraving scale and register across adjacent
    # panels. Flip the horizontal coordinate on the back for consistent handedness.
    uv = mesh.uv_layers.new(name='Engraving').data
    for face in mesh.polygons:
        n = face.normal
        axis = max(range(3), key=lambda k: abs(n[k]))
        a, b = (axis+1) % 3, (axis+2) % 3
        sign = 1 if n[axis] > 0 else -1
        for i in face.loop_indices:
            p = mesh.vertices[mesh.loops[i].vertex_index].co
            uv[i].uv = (p[a]*sign*1.5+.125, p[b]*1.5+.125)


def check_materials(gltf, packed):
    """Follow all three channel links after re-import and compare with binary glTF."""
    relics = 'ArcaneMonolith' in {node['name'] for node in gltf['nodes']}
    assert len(gltf['materials']) == (10 if relics else 7)
    assert len(packed) == len(gltf['images']) == (14 if relics else 10)
    pixels = np.empty((SIZE*SIZE, 4), np.float32)
    for image in packed:
        assert tuple(image.size) == (SIZE, SIZE) and image.packed_file.size > 0
        image.pixels.foreach_get(pixels.ravel())
        assert np.isfinite(pixels).all() and np.ptp(pixels[:, 0]) > .01
        if image.name.endswith('Brushed patina'):
            # Check the decoded sRGB endpoints against the linear bullion tint.
            low, high = pixels[:, :3].min(axis=0), pixels[:, :3].max(axis=0)
            assert np.allclose(((low+.055)/1.055)**2.4 * BULLION, ANTIQUE, atol=.01)
            assert np.all(high == 1)
        if image.name.endswith(' ORM'):
            assert image.colorspace_settings.name == 'Non-Color'
            ao, rough, metal = pixels[:, :3].T
            assert .15 <= ao.min() < .94 and ao.max() > .98
            assert .099 <= rough.min() < rough.max() <= .56
            if 'Brushed' in image.name:
                assert .90 <= metal.min() < metal.max() <= .99
                assert rough.min() < .14 and .38 < rough.max() <= .52
                assert ao.min() < .55
            print(image.name, 'AO range', float(ao.min()), float(ao.max()))

    assert any(np.allclose(m['pbrMetallicRoughness']['baseColorFactor'][:3], BULLION)
               for m in gltf['materials'])
    for mat in gltf['materials']:
        pbr = mat['pbrMetallicRoughness']
        assert 'normalTexture' in mat and 'baseColorTexture' in pbr and 'baseColorFactor' in pbr
        index = mat['occlusionTexture']['index']
        assert index == pbr['metallicRoughnessTexture']['index']
        image_name = gltf['images'][gltf['textures'][index]['source']]['name']
        assert image_name.endswith(' ORM')
        nodes = bpy.data.materials[mat['name']].node_tree.nodes
        group = next(n for n in nodes if n.type == 'GROUP' and n.node_tree.name == 'glTF Material Output')
        bsdf = nodes['Principled BSDF']
        for node, socket, channel in [(group, 'Occlusion', 'Red'), (bsdf, 'Roughness', 'Green'),
                                      (bsdf, 'Metallic', 'Blue')]:
            link = node.inputs[socket].links[0]
            assert link.from_socket.name == channel
            assert link.from_node.inputs[0].links[0].from_node.image.name == image_name
        if 'emissiveTexture' in mat:
            strength = mat['extensions']['KHR_materials_emissive_strength']['emissiveStrength']
            assert 3.4 <= strength <= 4.8
    assert sum('emissiveTexture' in m for m in gltf['materials']) == (7 if relics else 3)
    print('Verified occlusionTexture and round-trip ORM links:', len(gltf['materials']))


def export_and_check(out, names, expected_triangles):
    contact_patina(list(bpy.context.scene.objects))
    bpy.ops.export_scene.gltf(export_vertex_color='NAME', export_vertex_color_name='Patina',
                              filepath=str(out), export_format='GLB', export_yup=True,
                              export_apply=True, export_materials='EXPORT', export_image_format='AUTO',
                              export_texcoords=True, export_normals=True, export_tangents=True)
    with out.open('rb') as stream:
        stream.seek(12)
        length, tag = struct.unpack('<I4s', stream.read(8))
        assert tag == b'JSON'
        gltf = json.loads(stream.read(length))
    assert len(gltf['nodes']) == len(names) == (2 if 'ArcaneMonolith' in names else 13)
    assert all(im['mimeType'] == 'image/png' and 'bufferView' in im and 'uri' not in im
               for im in gltf['images'])
    assert sorted(gltf['scenes'][0]['nodes']) == list(range(len(names)))
    assert sorted(n['name'] for n in gltf['nodes']) == sorted(names)
    triangles = 0
    grounded = {'CoreBlade', *(f'OrbitShard{i}' for i in range(6))} if 'CoreBlade' in names else set()
    if 'ArcaneMonolith' in names:
        grounded.add('ArcaneMonolith')
    assert grounded.issubset(names)
    for node in gltf['nodes']:
        assert not {'matrix', 'translation', 'rotation', 'scale'}.intersection(node)
        primitives = gltf['meshes'][node['mesh']]['primitives']
        for primitive in primitives:
            triangles += gltf['accessors'][primitive['indices']]['count']//3
            assert {'NORMAL', 'TANGENT', 'TEXCOORD_0', 'COLOR_0'} <= primitive['attributes'].keys()
        if node['name'] in grounded:
            assert min(gltf['accessors'][p['attributes']['POSITION']]['min'][1]
                       for p in primitives) == 0
    bpy.ops.wm.read_factory_settings(use_empty=True)
    assert triangles == expected_triangles
    bpy.ops.import_scene.gltf(filepath=str(out), merge_vertices=False)
    objects = list(bpy.context.scene.objects)
    assert sorted(o.name for o in objects) == sorted(names)
    packed = [im for im in bpy.data.images if im.packed_file]
    print('Embedded images', len(gltf['images']), [(im.name, tuple(im.size)) for im in packed])
    check_materials(gltf, packed)
    total = 0
    for obj in sorted(objects, key=lambda o: o.name):
        assert obj.matrix_world.is_identity
        mesh = obj.data
        mesh.calc_loop_triangles()
        if obj.name in grounded:
            assert min(v.co.z for v in mesh.vertices) == 0
        assert all(t.area > 1e-12 for t in mesh.loop_triangles), obj.name
        for data, key, width in [(mesh.vertices, 'co', 3), (mesh.corner_normals, 'vector', 3),
                                 (mesh.uv_layers.active.data, 'uv', 2),
                                 (mesh.color_attributes[0].data, 'color', 4)]:
            values = np.empty((len(data), width), np.float32)
            data.foreach_get(key, values.ravel())
            assert len(data) and np.isfinite(values).all(), (obj.name, key)
            if key == 'vector':
                assert np.allclose(np.linalg.norm(values, axis=1), 1, atol=.001)
            if key == 'uv':
                loops = np.empty((len(mesh.loop_triangles), 3), np.int32)
                mesh.loop_triangles.foreach_get('loops', loops.ravel())
                a, b, c = values[loops].transpose(1, 0, 2).astype(float)
                assert np.all(np.linalg.det(np.stack((b-a, c-a), axis=1)) != 0), obj.name
        total += len(mesh.loop_triangles)
        print(obj.name, len(mesh.loop_triangles))
    print('Verified identity transforms and finite vertices:', len(objects), 'Y=0:', sorted(grounded))
    print('Blender', bpy.app.version_string, 'triangles', total, 'bytes', out.stat().st_size)
    assert total == expected_triangles and out.stat().st_size < 16_000_000


def build_solar():
    out = Path(__file__).resolve().parents[2] / "assets/props/skills/skill_solar_guillotine.glb"
    out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    maps = surface_maps('Solar')
    palette = [
        finish(maps, 'Eclipse glass', (.007,.012,.029), 'Peened'),
        finish(maps, 'Midnight facets', (.083,.113,.182), 'Peened'),
        finish(maps, 'Antique orichalcum', SATIN, 'Brushed', .025),
        finish(maps, 'Sun leaf', BULLION, 'Brushed', .045),
        finish(maps, 'Helios', (1,.29,.006), 'Prism', 4.75),
        finish(maps, 'Coronal ruby', (1,.012,.005), 'Prism', 3.85),
        finish(maps, 'Sirius', (.006,.67,1), 'Prism', 4.25)]
    black, steel, brass, gold, fire, ruby, ice = range(len(palette))
    verts, faces, colors, names = [], [], [], []


    def face(indices, color):
        faces.append(indices)
        colors.append(color)


    def loft(rows, color, loop=False, accent=None):
        n = len(rows[0])
        start = len(verts)
        for row in rows:
            verts.extend(row)
        for j in range(len(rows) if loop else len(rows)-1):
            a = start+j*n
            b = start+((j+1)%len(rows))*n
            for k in range(n):
                h = (k+1)%n
                face((a+k,a+h,b+h,b+k), accent if accent is not None and k%2 else color)
        if not loop:
            face(tuple(reversed(range(start,start+n))), color)
            face(tuple(range(len(verts)-n,len(verts))), color)


    def part(name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, [], faces)
        for mat in palette:
            mesh.materials.append(mat)
        for poly, color in zip(mesh.polygons, colors):
            poly.material_index = color
        prepare_mesh(mesh, fire)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        names.append(name)
        verts.clear()
        faces.clear()
        colors.clear()


    def ring(r, w, h, z, color, n=128, center=(0,0)):
        # Chamfered annulus
        section = [(-1,-.56),(-.78,-1),(.78,-1),(1,-.56),(1,.56),(.78,1),(-.78,1),(-1,.56)]
        loft([[(center[0]+cos(a)*(r+x*w/2),center[1]+sin(a)*(r+x*w/2),z+y*h/2) for x,y in section]
              for a in angles(n)], color, True)


    def angles(n):
        return [tau*i/n for i in range(n)]


    def jewel(start, end, width, depth, color, accent=None, profile=None, sides=8):
        a, b = Vector(start), Vector(end)
        axis = (b-a).normalized()
        ref = Vector((0,1,0)) if abs(axis.z) > .001 else Vector((0,0,1))
        u = ref.cross(axis).normalized()
        v = axis.cross(u)
        profile = profile or [(0,.035),(.63,1),(.77,.94),(1,.05)]
        loft([[a.lerp(b,t)+s*(u*width*cos(k)+v*depth*sin(k)) for k in angles(sides)]
              for t,s in profile], color, accent=accent)


    def spoke(a, r, end, z, w, h, color, accent=None, profile=None):
        jewel((r*cos(a),r*sin(a),z),(end*cos(a),end*sin(a),z),w,h,color,accent,profile)


    block = [(0,.74),(.09,1),(.91,1),(1,.74)]
    needle = [(0,.54),(.19,1),(.38,.82),(1,.025)]
    blade = [(0,.002),(.17,.59),(.27,.64),(.72,.83),(.81,1),(.84,.78),(.91,.75),(1,.19)]
    jewel((0,0,0),(0,0,4.55),.55,.166,black,steel,blade,8)
    jewel((0,0,4.02),(0,0,5.2),.14,.14,black,steel,block,12)
    for i in range(10):
        ring(.144,.042,.038,4.39+i*.075,brass if i%3 else gold,32)
    for side in (-1,1):
        for front in (-1,1):
            def line(z,x,d):
                return (side*x,front*d,z)
            jewel(line(.34,.042,.052),line(3.96,.21,.138),.055,.04,brass,gold,blade)
            jewel(line(.82,.21,.04),line(3.76,.44,.07),.043,.036,steel,gold,needle)
            for i in range(7):
                z = 3.07+i*.115
                jewel(line(z,.16,.13),line(z+.24,.31+i*.022,.094),.031,.026,brass,gold,block)
            # Nested stepped ribs follow the taper, with dark channels between fans.
            for i in range(6):
                z = .94+i*.343
                x = .221+i*.016
                for j,mat in enumerate((brass,gold)):
                    offset = .034*j
                    a = line(z,x-offset,.087+i*.004)
                    b = line(z+.16,x+.088-offset,.064+i*.005)
                    c = line(z+.34,x+.101-offset,.062+i*.005)
                    jewel(a,b,.016,.019,mat,profile=block,sides=4)
                    jewel(b,c,.016,.019,mat,profile=needle,sides=4)
    # Tapered recessed cells, twin lips and captured pins on both blade faces.
    for side in (-1,1):
        for front in (-1,1):
            for i in range(8):
                z = 1.06+i*.274
                x = side*(.19+i*.013)
                d = front*(.098+i*.005)
                for mat,w,offset in [(gold,.027,0),(black,.021,.009),(ruby,.008,.019)]:
                    y = d+front*offset
                    jewel((x,y,z),(x+side*.032,y,z+.207),w,.014,mat,profile=block,sides=8)
                jewel((x,d,z-.021),(x,d+.043*front,z-.021),.023,.023,gold,profile=block)
    for i in range(16):
        a = tau*i/16
        jewel((.141*cos(a),.141*sin(a),4.36),(.141*cos(a),.141*sin(a),5.11),
              .011,.011,gold,profile=block)
    part("CoreBlade")
    for f in (-1,1):
        jewel((0,f*.048,.21),(0,f*.198,4.15),.104,.068,fire,gold,blade,8)
        for s in (-1,1):
            jewel((s*.158,f*.077,.81),(s*.356,f*.105,3.68),.018,.021,fire,ruby,block)
            for i in range(5):
                z = 1.44+i*.31
                jewel((s*.107,f*.146,z),(s*.195,f*.118,z+.14),.016,.015,fire)
    # Paired insulated conduits with ferrules bordering the central plasma vein.
    for front in (-1,1):
        for side in (-1,1):
            def feed(t):
                return Vector((side*(.065+.059*t),front*(.105+.114*t),.9+t*2.9))
            jewel(feed(0),feed(1),.015,.015,fire,profile=block,sides=16)
            for j in range(11):
                t = (j+.25)/11
                jewel(feed(t),feed(t+.013),.025,.025,gold,profile=block)
    part("PlasmaFuller")

    for s in (-1,1):
        for i in range(6):
            x = .48+.183*i
            z = 5.37-.139*i
            jewel((s*(.09+.1*i),0,3.89),(s*x,0,z),.16,.122,brass,gold,needle,8)
            for f in (-1,1):
                jewel((s*(.14+.1*i),f*.108,4.04),(s*x,f*.039,z-.095),.038,.03,black,steel,needle)
        for i in range(3):
            jewel((0,0,3.6+i*.14),(s*(1.01+i*.19),0,4.22+i*.11),.156,.19,
                  black if i==1 else brass,gold,needle,8)
    for z,r in [(4.22,.32),(4.31,.235),(5.11,.196),(5.19,.153)]:
        ring(r*.66,r*.71,.077,z,gold,64)
    jewel((0,0,4.97),(0,0,5.48),.23,.23,brass,gold,None,10)
    for f in (-1,1):
        for d,w,c,edge in [(.162,.474,black,brass),(.24,.383,gold,brass),(.322,.28,ruby,fire)]:
            jewel((0,f*d,4.1-w*1.42),(0,f*d,4.1+w*1.42),w,.129,c,edge,[(0,.01),(.49,1),(1,.01)],8)
        # Sunken luminous channels framed by raised gold lips on both wings.
        for s in (-1,1):
            for i in range(4):
                x, z = .49+i*.173, 4.13+i*.071
                for sign in (-1,1):
                    for d,w,mat in [(.154,.057,brass),(.18,.041,black),(.195,.019,fire)]:
                        jewel((s*(x-.052),f*d,z+sign*.104),(s*(x+.051),f*d,z),
                              w,w*.61,mat,profile=block,sides=4)
    # Front and reverse rose windows. Raised bezels, alternating sunburst rays
    # and a table-cut heart sit proud of the stepped rosette.
    for f in (-1,1):
        def rose(a,r,d):
            return Vector((r*cos(a),f*d,4.1+r*sin(a)))
        for r,w,d,mat in [(.213,.029,.412,brass),(.185,.009,.437,gold),
                          (.146,.016,.452,black),(.131,.01,.469,gold)]:
            loft([[rose(a,r+w*cos(t),d+w*sin(t)) for t in angles(8)]
                  for a in angles(64)],mat,True)
        jewel(rose(0,0,.409),rose(0,0,.536),.134,.134,ruby,fire,
              [(0,.65),(.34,1),(.48,1),(.85,.68),(1,.45)],16)
        for i,a in enumerate(angles(16)):
            jewel(rose(a,.195,.419),rose(a,.33 if i%2 else .405,.288),
                  .033,.024,gold,brass,needle)
            jewel(rose(a,.215,.429),rose(a,.215,.459),.019,.019,ice if i%4==0 else gold,
                  profile=block,sides=8)
    part("GuardCrown")

    for outer,r in enumerate((1.6,2.6)):
        ring(r,.171,.092,0,black)
        for k in (-1,1):
            ring(r+.083*k,.048,.128,0,brass)
            ring(r+.05*k,.012,.021,.049,gold)
        if outer:
            ring(r-.29,.072,.082,0,gold)
        for i,a in enumerate(angles(72 if outer else 48)):
            spoke(a,r-.04,r+.04,.053,.012,.012,gold,profile=block)
            if i % (6 if outer else 4):
                for sign in (-1,1):
                    spoke(a+sign*.047/r,r-.068,r-(.219 if sign==1 else .18),0,
                          .032,.045,brass,gold,[(0,1),(.81,.84),(1,.54)])
            if i%3==1:
                spoke(a,r-.048,r+.048,.073,.039,.027,ice if i%2 else fire,profile=block)
        for i,a in enumerate(angles(12)):
            spoke(a,r+.16,r-(.37 if outer else .235),0,.133,.094,brass,gold,block)
            spoke(a,r+.11,r-.147,.076,.091,.051,black,steel,block)
            x,y = r*cos(a),r*sin(a)
            jewel((x,y,.092),(x,y,.225),.084,.084,fire if outer else ice,gold,None,8)
            if i%3==0:
                spoke(a,r-.09,r-.68,.021,.116,.057,gold,brass,needle)
                spoke(a,r-.11,r-.53,.064,.044,.023,fire,profile=needle)
            ring(.084,.022,.038,.131,gold,16,(x,y))
            for sign in (-1,1):
                b = a+sign*.109
                px,py = r*cos(b),r*sin(b)
                jewel((px,py,.039),(px,py,.084),.026,.026,brass,profile=block)
        # Lapped open diamonds bridge the gear train and the inner rail.
        for a in angles(24):
            for sign in (-1,1):
                b = a+sign*pi/24
                jewel(((r-.087)*cos(a),(r-.087)*sin(a),.008),
                      ((r-.264)*cos(b),(r-.264)*sin(b),.008),.017,.019,
                      gold if sign==1 else brass,profile=block,sides=6)
        part("GyroRingOuter" if outer else "GyroRingInner")

    ring(1.45,.182,.092,0,black)
    for r,c in [(1.35,gold),(1.54,brass),(1.208,fire)]:
        ring(r,.045,.078,0,c)
    for i,a in enumerate(angles(16)):
        tip = 2.19 if i%4==0 else 2.01 if i%2==0 else 1.82
        spoke(a,1.17,tip,0,.127,.079,brass,gold,needle)
        spoke(a,1.36,tip-.07,.054,.053,.035,fire,gold,needle)
        for s in (-1,1):
            spoke(a+s*.088,1.41,tip-.18,0,.051,.045,gold,brass,needle)
        x,y = 1.45*cos(a),1.45*sin(a)
        ring(.071,.027,.034,.083,gold,16,(x,y))
        jewel((x,y,.047),(x,y,.145),.07,.07,ruby,fire,None,12)
        for side in (-1,1):
            # Fine bowed ribs hold the halo together between the long rays.
            loft([[(cos(t)*(r+w*.012),sin(t)*(r+w*.012),.031+h*.014)
                   for w,h in [(1,0),(.5,1),(-.5,1),(-1,0),(-.5,-1),(.5,-1)]]
                  for j in range(11) for t,r in [(a+side*j*pi/160,1.62-.37*(j/10)**2)]],gold)
    part("HaloCrown")

    for r,c in [(1.32,brass),(1.48,black),(1.63,gold)]:
        ring(r,.127,.14,0,c)
    for a in angles(12):
        spoke(a,1.1,2.02,.025,.259,.159,black,steel,needle)
        for k in range(-2,3):
            spoke(a+k*.041,1.21,2.15-.144*abs(k),.132,.058,.068,brass,gold,needle)
        spoke(a,1.24,1.99,.193,.042,.035,fire,profile=needle)
        for s in (-1,1):
            b = a+s*.2
            x,y = 1.49*cos(b),1.49*sin(b)
            ring(.074,.024,.041,.074,brass,16,(x,y))
            jewel((x,y,.026),(x,y,.136),.065,.065,ruby,gold,None,10)
    part("ImpactAnvilRing")

    def orbit_shard():
        jewel((0,0,0),(0,0,1.5),.204,.204,black,steel,blade,8)
        for a in angles(4):
            x,y = cos(a),sin(a)
            jewel((x*.046,y*.046,.17),(x*.215,y*.215,1.46),.037,.043,gold,brass,blade)
            jewel((x*.144,y*.144,.83),(x*.308,y*.308,1.41),.068,.062,brass,gold,needle)
        ring(.172,.082,.062,1.18,gold,48)
        ring(.167,.054,.041,1.11,fire,48)
        jewel((0,0,1.16),(0,0,1.59),.231,.231,fire,ruby,
              [(0,.035),(.42,1),(.48,1),(.84,.43),(1,.024)],16)
        for a in angles(4):
            x,y = cos(a),sin(a)
            jewel((x*.212,y*.212,1.35),(x*.034,y*.034,1.57),.022,.019,gold,profile=needle)
        for z,r in [(.96,.157),(1.037,.166),(1.282,.188)]:
            ring(r,.026,.028,z,brass,40)
        for i,a in enumerate(angles(12)):
            x,y = cos(a),sin(a)
            jewel((x*.151,y*.151,.98),(x*.197,y*.197,1.28),.022,.022,
                  gold if i%3 else ice,profile=block,sides=8)
            jewel((x*.182,y*.182,1.18),(x*.232,y*.232,1.18),.024,.024,
                  ruby if i%3 else gold,profile=block,sides=8)
        part("OrbitShard0")


    orbit_shard()
    for i in range(1,6):
        shard = bpy.data.objects["OrbitShard0"].copy()
        shard.name = f"OrbitShard{i}"
        bpy.context.collection.objects.link(shard)
        names.append(shard.name)

    export_and_check(out, names, 182_756)


if __name__ == '__main__':
    build_solar()
