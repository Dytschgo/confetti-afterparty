"""Night Limited. Blender 5.3 -b --factory-startup -P skill_phantom_express.py.
Geometry is authored in Godot coordinates. The relics generator reuses the
UV, metal finishing and round-trip helpers below through runpy.
"""
from pathlib import Path
import json
import runpy
import bpy
import bmesh
import math
from math import sin, cos, pi, tau
from mathutils import Matrix, Vector
from functools import lru_cache
import struct
from time import perf_counter
import numpy as np

bpy.ops.wm.read_factory_settings(use_empty=True)
out = Path(__file__).resolve().parents[2] / "assets/props/skills"
materials = []
parts = {}


def mat(name, rgb, metal=.8, glow=0, alpha=1):
    m = bpy.data.materials.new(name)
    s = m.node_tree.nodes.get("Principled BSDF").inputs
    s["Base Color"].default_value = (*rgb, 1)
    s["Metallic"].default_value = metal
    s["Roughness"].default_value = .24
    s["Emission Color"].default_value = (*rgb,1)
    s["Emission Strength"].default_value = glow
    if alpha < 1:
        s["Alpha"].default_value = alpha
        m.surface_render_method = 'BLENDED'
        m.use_backface_culling = True
    materials.append(m)
    return len(materials)-1


gold = mat("Champagne brass", (.96,.49,.085), .94)
bronze = mat("Antique bronze", (.38,.115,.034))
navy = mat("Midnight enamel", (.012,.041,.112), .58)
silver = mat("Platinum", (.68,.82,.96),.9)
amber = mat("Arc light", (1,.49,.095),.12,3.1)
ice = mat("Cherenkov", (.018,.9,1),.15,3)
rose = mat("Orchid", (1,.018,.31),.2,2)


def add(name, material, verts, faces, smooth=False):
    v,f,m = parts.setdefault(name, ([],[],[]))
    base = len(v)
    v.extend((x,-z,y) for x,y,z in verts)
    f.extend(tuple(i+base for i in face) for face in faces)
    m.extend([(material,smooth)]*len(faces))


@lru_cache(None)
def rounded(size, bevel, seg):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm,size=1)
    bmesh.ops.scale(bm,vec=Vector(size),verts=list(bm.verts))
    if bevel:
        bmesh.ops.bevel(bm,geom=list(bm.edges),offset=min(min(size)*.45,bevel),segments=seg,affect='EDGES')
    bm.verts.index_update()
    data = [v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return data


def box(name,m,p,size,b=.015,a=0,axis='Y',seg=2):
    v,f = rounded(size,b,seg)
    rot = Matrix.Rotation(a,3,axis)
    add(name,m,[rot@q+Vector(p) for q in v],f)


def strip(n,k):
    return [(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i)
            for j in range(k-1) for i in range(n)]


def rod(name,m,a,b,r,n=16,r2=None,smooth=True):
    u = (Vector(b)-Vector(a)).normalized()
    v = u.orthogonal().normalized()
    w = u.cross(v)
    verts = [Vector(p)+rad*(v*cos(tau*i/n)+w*sin(tau*i/n))
             for p,rad in [(a,r),(b,r if r2 is None else r2)] for i in range(n)]
    add(name,m,verts,strip(n,2),smooth)
    add(name,m,verts,[tuple(reversed(range(n))),tuple(range(n,2*n))])


def hoop(name,m,p,r,t,axis='Y',n=64,k=10,arc=tau):
    rot = Vector((0,0,1)).rotation_difference(Vector({'X':(1,0,0),'Y':(0,1,0),'Z':(0,0,1)}[axis]))
    verts = []
    for i in range(n+1):
        a = arc*i/n
        for j in range(k):
            b = tau*j/k
            d = r+t*cos(b)
            verts.append(Vector(p)+rot@Vector((d*cos(a),d*sin(a),-t*sin(b))))
    add(name,m,verts,strip(k,n+1),True)


# Most hard-surface parts tile at world scale. Sweeps and inlaid panels supply
# continuous UVs per corner (including the wrap seam) in place of box projection.
charts = {}


def panel(part, m, verts, faces, uv, smooth=False):
    offset = len(parts[part][1]) if part in parts else 0
    charts.setdefault(part, []).append((offset, uv))
    add(part, m, verts, faces, smooth)


def sweep(part, m, rows, repeat=1, height=1, smooth=True):
    n = len(rows[0])
    k = len(rows)
    uv = [[(repeat * (i + u) / n, height * (j + v) / (k - 1))
           for u, v in ((0,0), (1,0), (1,1), (0,1))]
          for j in range(k-1) for i in range(n)]
    panel(part, m, [v for row in rows for v in row], strip(n, k), uv, smooth)


def image_map(m, name, rgb, socket, strength=1):
    height,width = rgb.shape[:2]
    img = bpy.data.images.new(name, width=width, height=height, alpha=False)
    normal = socket == "Normal"
    if normal or socket == "ORM":
        img.colorspace_settings.name = 'Non-Color'
    pixels = np.ones((height,width,4), np.float32)
    pixels[:,:,:3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(pixels.ravel())
    img.pack()
    tree = materials[m].node_tree
    bsdf = tree.nodes.get("Principled BSDF")
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    output = tex.outputs["Color"]
    if socket == "ORM":
        split = tree.nodes.new("ShaderNodeSeparateColor")
        tree.links.new(output,split.inputs[0])
        tree.links.new(split.outputs[1],bsdf.inputs["Roughness"])
        tree.links.new(split.outputs[2],bsdf.inputs["Metallic"])
        return
    if normal:
        bump = tree.nodes.new("ShaderNodeNormalMap")
        bump.inputs["Strength"].default_value = strength
        tree.links.new(output, bump.inputs["Color"])
        output = bump.outputs["Normal"]
    elif socket == "Emission Color":
        bsdf.inputs["Emission Strength"].default_value = strength
    tree.links.new(output, bsdf.inputs[socket])


def normal_map(height):
    dx, dy = [np.roll(height, 1, axis) - np.roll(height, -1, axis) for axis in (1, 0)]
    normals = np.stack((dx, dy, np.ones_like(dx)), axis=-1)
    return .5 + .5 * normals / np.linalg.norm(normals, axis=-1, keepdims=True)


def coach_finishes():
    # Load the same periodic bullion as the frame and servitors, without
    # executing their scene builder or writing bytecode into the checkout.
    bullion = runpy.run_path(str(Path(__file__).with_name("skill_typhoon_drones.py")))["bullion"]
    v,u = (np.indices((1024,1024))+.5)/1024
    for name,channels,socket in zip(("Spun brass","Bullion hairlines","Brushed"),
                                    bullion(u,v),("Base Color","Normal","ORM")):
        image_map(gold,name,np.stack(channels,axis=-1),socket)
    materials[gold].node_tree.nodes["Principled BSDF"].inputs["Anisotropic"].default_value = .42

    # Recessed coach joints and twelve crowned fasteners per panel.
    seam = np.minimum(u,1-u)
    bolt = np.hypot(seam-.035,(v*12%1-.5)/12)
    groove = np.exp(-(seam/.005)**2)
    head = np.exp(-(bolt/.0098)**2)
    rim = np.exp(-((bolt-.014)/.0026)**2)
    height = -3.2*groove + 4.1*head - .95*rim
    image_map(navy,"Riveted coach seams",normal_map(height),"Normal")
    flake = np.sin(tau*(v*191+u*2))*.009 + np.cos(tau*(4*u-v))*.036
    color = 1 + flake - .45*groove + .16*head - .34*rim
    image_map(navy,"Royal cobalt",color[...,None]*[.038,.205,.618],"Base Color")
    rough = .132 + .34*flake + .074*groove + .05*rim - .022*head
    orm = np.stack((np.ones_like(u),rough,np.full_like(u,.34)),axis=-1)
    image_map(navy,"Cobalt lacquer",orm,"ORM")
    enamel = materials[navy].node_tree.nodes["Principled BSDF"].inputs
    enamel["Coat Weight"].default_value = 1
    enamel["Coat Roughness"].default_value = .04
    for m,rough in ((silver,.17),(bronze,.31)):
        materials[m].node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = rough
    for m,strength in ((amber,4.35),(ice,4.1),(rose,3.65)):
        materials[m].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = strength
    return u,v


def finishes(relic=False):
    if not relic:
        return coach_finishes()
    rng = np.random.default_rng(1938)
    v, u = (np.indices((512,512)) + .5) / 512
    # Periodic cellular dimples and directional rolling marks.
    hammer = np.full_like(v, 4)
    jitter = rng.uniform(.1,.9,(24,24,2))
    x, y = u*24, v*24
    for dx in (-1,0,1):
        for dy in (-1,0,1):
            a, b = x.astype(int)+dx, y.astype(int)+dy
            origin = jitter[b%24,a%24]
            hammer = np.minimum(hammer,(x-a-origin[:,:,0])**2+(y-b-origin[:,:,1])**2)
    brush = rng.normal(0,.048,(512,1)) + .048*np.sin(tau*(v*114+u*2))
    brush += .035*np.sin(tau*(v*37-u*4)) + rng.normal(0,.022,u.shape)
    facets = np.minimum(hammer,.65) * .46 + .88
    stone = facets + .07*np.sin(31*u+7*np.sin(13*v+3*u)) + .32*brush
    image_map(navy, "Hammered obsidian", stone[...,None]*[.125,.086,.235], "Base Color")
    image_map(gold, "Brushed antique gold", (1+brush)[...,None]*[.91,.62,.215], "Base Color")
    image_map(navy, "Obsidian facets", normal_map(hammer*2), "Normal", .53)
    enamel = materials[navy].node_tree.nodes.get("Principled BSDF").inputs
    enamel["Metallic"].default_value = .26
    enamel["Coat Weight"].default_value = .23
    enamel["Coat Roughness"].default_value = .19
    for m, rough in ((gold,.23),(navy,.32),(silver,.19),(bronze,.34)):
        materials[m].node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = rough
    return u, v


def unwrap(mesh, name):
    mesh.update()
    uv = mesh.uv_layers.new(name="UVMap")
    points = np.empty((len(mesh.vertices),3), np.float32)
    mesh.vertices.foreach_get("co",points.ravel())
    indices = np.empty(len(mesh.loops),np.int32)
    mesh.loops.foreach_get("vertex_index",indices)
    normals = np.empty((len(mesh.polygons),3), np.float32)
    mesh.polygons.foreach_get("normal",normals.ravel())
    lengths = np.empty(len(normals),np.int32)
    mesh.polygons.foreach_get("loop_total",lengths)
    axis = np.repeat(np.abs(normals).argmax(axis=1),lengths)
    # Horizontal grain on all vertical faces.
    coords = points[indices[:,None],np.array([[1,2],[0,2],[0,1]])[axis]]
    coords *= 1.42
    for start, chart in charts.get(name,[]):
        first = mesh.polygons[start].loop_start
        values = np.asarray(chart,np.float32).reshape(-1,2)
        coords[first:first+len(values)] = values
    uv.data.foreach_set("uv",np.ascontiguousarray(coords).ravel())


ATLAS = 2048


def bake_devices(scene):
    prefs = bpy.context.preferences.addons['cycles'].preferences
    for backend in ('OPTIX','CUDA'):
        try:
            prefs.compute_device_type = backend
            prefs.refresh_devices()
        except (TypeError, RuntimeError):
            continue
        cards = [d for d in prefs.devices if d.type == backend]
        if cards:
            card = next((d for d in cards if '5070 Ti' in d.name), cards[0])
            for d in prefs.devices:
                d.use = d.id == card.id
            scene.cycles.device = 'GPU'
            yield backend + ' ' + card.name
    scene.cycles.device = 'CPU'
    yield 'CPU'


def bake_atlas():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.view_settings.view_transform = 'AgX'
    scene.cycles.samples = 32
    scene.world = bpy.data.worlds.new("Contact shadows")
    scene.world.light_settings.distance = .235

    # Bake all rigid surfaces in one pass. The coach, gate and astrolabe
    # instance independently at runtime and must not shadow the shared origin.
    verts, faces, smooth, spans = [], [], [], {}
    shifts = {car: 10, gate: 20, "CelestialAstrolabe": 10}
    for name,(v,f,m) in parts.items():
        if name == lamp:
            continue
        offset = len(verts)
        verts.extend((x+shifts.get(name,0),y,z) for x,y,z in v)
        faces.extend(tuple(i+offset for i in face) for face in f)
        smooth.extend(s for _,s in m)
        spans[name] = sum(map(len,f))
    mesh = bpy.data.meshes.new("Bake surface")
    mesh.from_pydata(verts,[],faces)
    mesh.polygons.foreach_set("use_smooth",np.asarray(smooth,np.bool_))
    mesh.update()
    proxy = bpy.data.objects.new(mesh.name,mesh)
    bpy.context.collection.objects.link(proxy)
    bpy.context.view_layer.objects.active = proxy
    proxy.select_set(True)
    mesh.uv_layers.new(name="AO")
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), margin_method='FRACTION',
                             island_margin=1.5/ATLAS, correct_aspect=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    coords = np.empty((len(mesh.loops),2),np.float32)
    mesh.uv_layers.active.data.foreach_get("uv",coords.ravel())
    uv = {}
    first = 0
    indices = np.empty(len(mesh.loops),np.int32)
    mesh.loops.foreach_get("vertex_index",indices)
    assert np.array_equal(indices,np.fromiter((i for f in faces for i in f),np.int32))
    for name,count in spans.items():
        uv[name] = coords[first:first+count]
        first += count

    paint = bpy.data.materials.new("Bake target")
    mesh.materials.append(paint)
    tree = paint.node_tree
    tex = tree.nodes.new("ShaderNodeTexImage")
    tree.nodes.active = tex
    # Supersample the subpixel rivets and meridian ticks, then filter to 2K.
    size = ATLAS*2
    target = bpy.data.images.new("Bake",width=size,height=size,alpha=False)
    target.colorspace_settings.name = 'Non-Color'
    tex.image = target
    pixels = np.empty((size,size,4),np.float32)

    # Cycles pointiness is signed around 0.5. Lift convex rims and deepen
    # concave bevels without tinting emission or the tiled finish textures.
    geometry = tree.nodes.new("ShaderNodeNewGeometry")
    emission = tree.nodes.new("ShaderNodeEmission")
    tree.links.new(geometry.outputs["Pointiness"],emission.inputs["Color"])
    tree.links.new(emission.outputs[0],tree.nodes["Material Output"].inputs["Surface"])
    tree.nodes.active = tex

    def bake(kind, samples):
        scene.cycles.samples = samples
        start = perf_counter()
        result = bpy.ops.object.bake(type=kind, margin=3, margin_type='EXTEND', use_clear=True)
        if 'FINISHED' not in result:
            raise RuntimeError(f"Cycles {kind} bake failed")
        target.pixels.foreach_get(pixels.ravel())
        print("BAKE", kind, device, scene.cycles.samples, "samples",
              round(perf_counter()-start,3),"seconds",flush=True)
        return pixels[:,:,0].copy()

    for device in bake_devices(scene):
        try:
            ao = bake('AO',64 if lamp in parts else 32)
            if ao.max() < .9:
                raise RuntimeError("Empty AO bake")
            curvature = bake('EMIT',1)
            if np.ptp(curvature[curvature > 0]) < .05:
                raise RuntimeError("Missing edge curvature")
            break
        except RuntimeError as error:
            if device == 'CPU':
                raise
            print("Retrying after", device, error)
    scene.cycles.samples = 32
    relief = np.clip((curvature-.5)*1.4,-.12,.12)
    if lamp in parts:
        value = np.clip(.16+.84*ao**1.12 + relief,.12,1)
    else:
        value = np.clip(.34+.62*ao + relief,.22,1)
    # Empty texels must stay light or distant mip levels darken the trim.
    value[(curvature == 0) & (ao == 0)] = .92
    value = value.reshape(ATLAS,2,ATLAS,2).mean(axis=(1,3))
    if lamp in parts:
        # The volume must neither cast shadows nor inherit wheel occlusion.
        # Put a continuous copy of its UV strip in a clear, padded atlas tile.
        empty = (curvature == 0) & (ao == 0)
        free = empty.reshape(ATLAS//32,64,ATLAS//32,64).all(axis=(1,3))
        row,col = np.argwhere(free)[0]*32
        value[row:row+32,col:col+32] = 1
        strip_uv = np.asarray(charts[lamp][0][1],np.float32).reshape(-1,2)
        uv[lamp] = (strip_uv*16 + np.array([col+8,row+8],np.float32))/ATLAS
    bpy.data.images.remove(target)
    atlas = bpy.data.images.new("Cycles contact AO",width=ATLAS,height=ATLAS,alpha=False)
    atlas.colorspace_settings.name = 'Non-Color'
    pixels = np.empty((ATLAS,ATLAS,4),np.float32)
    pixels[:,:,:3] = (np.round(value*63)/63)[:,:,None]
    pixels[:,:,3] = 1
    atlas.pixels.foreach_set(pixels.ravel())
    atlas.pack()
    bpy.data.objects.remove(proxy,do_unlink=True)
    bpy.data.meshes.remove(mesh)
    bpy.data.materials.remove(paint)

    group = bpy.data.node_groups.new("glTF Material Output","ShaderNodeTree")
    group.interface.new_socket(name="Occlusion",in_out='INPUT',socket_type='NodeSocketFloat')
    for idx in sorted({i for name in uv for i,_ in parts[name][2]}):
        tree = materials[idx].node_tree
        mapping = tree.nodes.new("ShaderNodeUVMap")
        mapping.uv_map = "AO"
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.image = atlas
        output = tree.nodes.new("ShaderNodeGroup")
        output.node_tree = group
        output.name = group.name
        tree.links.new(mapping.outputs["UV"],tex.inputs["Vector"])
        tree.links.new(tex.outputs["Color"],output.inputs["Occlusion"])
    return uv


def verify_gltf(gltf):
    opaque = [m for m in gltf["materials"] if m.get("alphaMode","OPAQUE") == "OPAQUE"]
    assert len(opaque) == len(gltf["materials"]) - int(lamp in parts)
    for material in gltf["materials"]:
        ao = material["occlusionTexture"]
        assert ao["texCoord"] == 1
        source = gltf["textures"][ao["index"]]["source"]
        assert gltf["images"][source]["name"] == "Cycles contact AO"
        strength = material.get("extensions",{}).get("KHR_materials_emissive_strength")
        if strength:
            if lamp in parts:
                assert 3.399 <= strength["emissiveStrength"] <= 4.8
            else:
                assert 2 <= strength["emissiveStrength"] <= 3.2
        if lamp in parts and material["name"] in ("Champagne brass","Midnight enamel"):
            pbr = material["pbrMetallicRoughness"]
            assert "normalTexture" in material and "metallicRoughnessTexture" in pbr and "baseColorTexture" in pbr
            if material["name"] == "Midnight enamel":
                coat = material["extensions"]["KHR_materials_clearcoat"]
                assert coat["clearcoatFactor"] == 1 and abs(coat["clearcoatRoughnessFactor"]-.04) < 1e-5
    print("VERIFIED occlusionTexture on TEXCOORD_1:",len(gltf["materials"]),"materials")
    count = 0
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            assert prim.get("mode",4) == 4
            count += gltf["accessors"][prim["indices"]]["count"] // 3
            assert "TEXCOORD_1" in prim["attributes"]
            if mesh["name"] == lamp:
                assert len(mesh["primitives"]) == 1
                material = gltf["materials"][prim["material"]]
                assert material["alphaMode"] == "BLEND"
                tint = material["pbrMetallicRoughness"]
                assert 0 < tint["baseColorFactor"][3] < 1
                texture = gltf["textures"][tint["baseColorTexture"]["index"]]
                assert gltf["samplers"][texture["sampler"]]["wrapT"] == 33071
    return count


def verify_beam(mesh, uv):
    assert len(mesh.polygons) == 128
    # Imported UVs are bottom-up again. Every triangle spans both open
    # boundaries, and the only duplicated positions are the two U seams.
    u,v = uv.T
    assert np.array_equal(np.unique(u),np.arange(65)/64)
    assert np.array_equal(np.unique(v),[0,1])
    assert np.all(np.ptp(u.reshape(-1,3),axis=1) == 1/64)
    assert np.all(np.ptp(v.reshape(-1,3),axis=1) == 1)
    assert len({tuple(p.co) for p in mesh.vertices}) == 128
    for loop,normal,x,y in zip(mesh.loops,mesh.corner_normals,u,v):
        radial = Vector((cos(tau*x),0,-sin(tau*x)))
        center = Vector((0,3.31,1.37) if y else (0,7,1.08))
        expected = center + radial*(.19 if y else 1.06)
        assert (mesh.vertices[loop.vertex_index].co-expected).length < 1e-5
        assert normal.vector.dot(radial) > .94
    fade = next(im for im in bpy.data.images if tuple(im.size) == (8,512))
    alpha = np.array(fade.pixels[:]).reshape(512,8,4)[:,0,3]
    assert alpha[0] == 0 and alpha[-1] == 1 and np.all(np.diff(alpha) >= 0)
    assert len(np.unique(alpha)) > 180
    print("VERIFIED beam: 64 segments, no caps, outward normals, glTF V=0 lens to V=1 tip")


def finish(file, roots, pivots=None):
    pivots = pivots or {}
    atlas_uv = bake_atlas()
    objects = {}
    for name,(v,f,m) in parts.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(v,[],f)
        used = sorted(set(i for i,_ in m))
        for i in used:
            mesh.materials.append(materials[i])
        for poly,(i,s) in zip(mesh.polygons,m):
            poly.material_index = used.index(i)
            poly.use_smooth = s
        unwrap(mesh,name)
        if name in atlas_uv:
            mesh.uv_layers.new(name="AO").data.foreach_set("uv",atlas_uv[name].ravel())
            mesh.uv_layers.active_index = 0
            mesh.uv_layers[0].active_render = True
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        objects[name] = obj
        if name in pivots:
            x,y,z = pivots[name]
            obj.location = (x,-z,y)
            mesh.transform(Matrix.Translation(-obj.location))
    for name,obj in objects.items():
        if name.startswith(('Wheel_', 'Link_')):
            obj.parent = objects['DriveWheels']
    path = out / (file+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_yup=True,
                              export_cameras=False, export_image_format='AUTO')
    binary = path.read_bytes()
    gltf = json.loads(binary[20:20+struct.unpack_from('<I',binary,12)[0]])
    assert all("bufferView" in img and "uri" not in img for img in gltf["images"])
    assert {gltf["nodes"][i]["name"] for i in gltf["scenes"][0]["nodes"]} == set(roots)
    triangles = verify_gltf(gltf)
    print("EMBEDDED", [img["name"] for img in gltf["images"]])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    bpy.context.view_layer.update()
    assert set(bpy.data.objects.keys()) == set(parts)
    count = 0
    for obj in bpy.context.scene.objects:
        mesh = obj.data
        assert len(mesh.uv_layers) == 2
        uv = np.empty((len(mesh.loops),2),np.float32)
        # The coach retains its original n-gon caps. The importer derives
        # tangent frames from UV0, so every triangle must have nonzero UV area.
        for i,layer in enumerate(mesh.uv_layers):
            layer.data.foreach_get("uv",uv.ravel())
            assert np.isfinite(uv).all()
            if i == 1:
                assert uv.min() >= 0 and uv.max() <= 1
            a,b,c = uv.reshape(-1,3,2).transpose(1,0,2)
            assert np.all((b-a)[:,0]*(c-a)[:,1] != (c-a)[:,0]*(b-a)[:,1]), obj.name
            if obj.name == lamp and i == 0:
                verify_beam(mesh,uv)
        assert all(math.isfinite(c) for v in mesh.vertices for c in v.co)
        assert all(.99 < n.vector.length < 1.01 for n in mesh.corner_normals)
        assert all(p.area > 0 for p in mesh.polygons), obj.name
        low = min((obj.matrix_world @ v.co).z for v in mesh.vertices)
        if obj.name in pivots or obj.name in ("ArcaneMonolith","TenderCar","PortalArch"):
            assert abs(low) < 1e-5, (obj.name,low)
        x,y,z = pivots.get(obj.name,(0,0,0))
        assert (obj.location-Vector((x,-z,y))).length < 1e-5
        if obj.name.startswith(("Wheel_","Link_")):
            assert obj.parent.name == wheels
        count += len(mesh.loop_triangles)
        print("CHECK", obj.name, len(mesh.loop_triangles), "floor", round(low,5))
    packed = [im for im in bpy.data.images if im.packed_file]
    assert len(packed) == len(gltf['images'])
    assert count == triangles
    print("TEXTURES",{im.name:tuple(im.size) for im in packed})
    for im in packed:
        expected = (1024,1024) if pivots else (512,512)
        if im.name == "Cycles contact AO":
            expected = (ATLAS,ATLAS)
        elif im.name == "Lamp extinction":
            expected = (8,512)
        assert tuple(im.size) == expected,im.name
    if pivots:
        assert count == 149624 and len(binary) < 16_000_000
    else:
        assert 90000 <= count <= 160000 and len(binary) < 10000000
    print("VERIFIED", bpy.app.version_string, file, count, "triangles", len(binary), "bytes",len(packed),"images")


def stud(part, m, p, normal, r, n=8):
    d = Vector(normal).normalized()
    a = Vector(p)
    rod(part,m,a-d*r*.12,a+d*r*.52,r,n,r*.73)


def path_rods(part, m, path, radius, n=10):
    for a,b in zip(path,path[1:]):
        rod(part,m,a,b,radius,n)


def loft(part,m,sections,power=.54,n=64):
    def curve(x):
        return math.copysign(abs(x)**power,x)
    rows = [[(w*curve(cos(i*tau/n)), y+h*curve(sin(i*tau/n)), z)
             for i in range(n)] for z,y,w,h in sections]
    # Longitudinal panel seams and grain follow the fuselage.
    sweep(part,m,rows,6, max(.05,sections[-1][0]-sections[0][0]))
    add(part,m,rows[0]+rows[-1],[tuple(reversed(range(n))),tuple(range(n,2*n))])


def glazing(part,m,s,x,y,z,w,h):
    points = [(s*x,y+dy*h,z+dz*w) for dz,dy in ((-.5,-.5),(-.5,.5),(.5,.5),(.5,-.5))]
    uv = [(0,0),(0,1),(1,1),(1,0)]
    if s < 0:
        points.reverse()
        uv.reverse()
    panel(part,m,points,[(0,1,2,3)],[uv])


body, plow, lamp, wheels, car, gate = ("LocomotiveBody","Cowcatcher","HeadlampBeam",
                                       "DriveWheels","TenderCar","PortalArch")


def headlamp_beam():
    # Clockwise around -Z. Only the UV seam splits at export. Blender's V
    # runs bottom-up, so the exporter flips the lens to glTF V=0.
    fog = mat("Beam 0", (1,.69,.24), 0, 3.4, .21)
    rows = [[(r*cos(-i*tau/64), y+r*sin(-i*tau/64), z) for i in range(64)]
            for r,y,z in ((.19,1.37,-3.31),(1.06,1.08,-7))]
    uv = [[(i/64,1),((i+1)/64,1),((i+1)/64,0),(i/64,0)] for i in range(64)]
    panel(lamp,fog,rows[0]+rows[1],strip(64,2),uv,True)

    # Clamp both ends to avoid a bright mip seam at the open mouth.
    img = bpy.data.images.new("Lamp extinction", width=8, height=512, alpha=True)
    pixels = np.ones((512,8,4),np.float32)
    pixels[:,:,:3] = (1,.69,.24)
    t = np.linspace(0,1,512)
    pixels[:,:,3] = (t**2 * (3-2*t) * np.exp(-1.65*(1-t)))[:,None]
    img.pixels.foreach_set(pixels.ravel())
    img.pack()
    tree = materials[fog].node_tree
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.extension = 'EXTEND'
    inputs = tree.nodes["Principled BSDF"].inputs
    opacity = tree.nodes.new("ShaderNodeMath")
    opacity.operation = 'MULTIPLY'
    opacity.inputs[1].default_value = inputs["Alpha"].default_value
    tree.links.new(tex.outputs["Alpha"],opacity.inputs[0])
    tree.links.new(opacity.outputs[0],inputs["Alpha"])
    tree.links.new(tex.outputs["Color"],inputs["Base Color"])


def streamliner():
    u,v = finishes()
    glass = mat("Dining car glass", (.32,.105,.022),.17)
    shade = (.57+.43*np.sin(pi*u)**.4)*(.54+.46*v)
    shade *= 1-.22*np.exp(-((v-.75)/.02)**2)-.15*np.exp(-((u-.18)/.045)**2)
    image_map(glass,"Tungsten silk shades",shade[...,None]*[1,.677,.292],"Emission Color",4.65)
    stripe = mat("Electroluminescent trim",(.025,.12,.19),.32)
    band = np.where((np.abs(v-.5)<.21)[...,None],[.11,.91,1.],[1.,.67,.18])
    band *= np.where((np.abs(np.abs(v-.5)-.27)<.055)[...,None],.07,.95)
    image_map(stripe,"Cyan and gold pinwire",band,"Emission Color",3.65)

    # Bullet-shaped nose, rolled shoulder and clerestory cab.
    loft(body,navy,[(-3.12,1.12,.13,.14),(-3.08,1.13,.34,.31),(-2.94,1.16,.56,.47),
        (-2.7,1.22,.76,.62),(-2.3,1.29,.89,.69),(-1.8,1.34,.96,.74),
        (-1,1.36,.97,.77),(1,1.36,.97,.77),(1.47,1.48,.98,.88),(1.7,1.5,.98,.93),
        (2.54,1.5,.98,.93),(2.7,1.45,.94,.89),(2.77,1.4,.85,.78)],.64,96)
    box(body,bronze,(0,.68,.06),(1.68,.44,5.29),.16,seg=4)
    box(body,gold,(0,2.415,2.04),(1.94,.11,1.41),.05,seg=4)
    box(body,navy,(0,2.48,2.04),(1.81,.12,1.29),.055,seg=4)
    for j in range(-3,4):
        box(body,silver if j else gold,(j*.22,2.542,2.04),(.036,.026,1.12),.012)
    for z in (-1.45,-.68,.09,.86):
        for d,m in ((-.048,gold),(0,bronze),(.048,gold)):
            loft(body,m,[(z+d+off,1.36,.986+step,.789+step)
                         for off,step in ((-.022,0),(-.013,.009),(.013,.009),(.022,0))],.64)
        for j in range(21):
            a = j*pi/20
            x,y = math.copysign(abs(cos(a))**.64,cos(a)),sin(a)**.64
            stud(body,silver,(x*.995,1.36+.798*y,z),(x,y,0),.021)
    # Fluted stack with dark bore, nickel lip and blue pilot flame.
    for y,h,r,top,m in ((1.875,.17,.332,.3,bronze),(2.042,.155,.29,.233,navy),
                         (2.187,.056,.248,.284,gold),(2.24,.016,.255,.255,bronze)):
        rod(body,m,(0,y,-1.99),(0,y+h,-1.99),r,48,top)
    for j in range(24):
        a = tau*j/24
        rod(body,silver,(.295*cos(a),2.03,-1.99+.295*sin(a)),(.241*cos(a),2.19,-1.99+.241*sin(a)),.012,8)
    hoop(body,gold,(0,2.25,-1.99),.277,.021,n=64,k=8)
    hoop(body,ice,(0,2.258,-1.99),.199,.009,n=48,k=6)
    for s in (-1,1):
        # Inset wraparound windscreen with a brass reveal and a rubber gasket.
        rake = Matrix.Rotation(1.102,3,'X')
        center = Vector((s*.377,2.276,1.221))
        for m,w,h,d in ((gold,.735,.485,0),(bronze,.694,.451,-.012)):
            box(body,m,center+rake@Vector((0,0,d)),(w,h,.081),.035,1.102,'X',3)
        uv = [(0,0),(0,1),(1,1),(1,0)]
        pane = [center+rake@Vector(((x-.5)*.643,(y-.5)*.392,-.055)) for x,y in uv]
        panel(body,glass,pane,[(0,1,2,3)],[uv])
        for j in (-1,1):
            box(body,gold,center+rake@Vector((.342*j,0,-.059)),(.037,.456,.044),.012,1.102,'X')
        box(body,silver,center+rake@Vector((0,.201,-.062)),(.719,.035,.067),.016,1.102,'X')
        for i in range(3):
            z = 1.625+i*.379
            box(body,gold,(s*.973,1.972,z),(.086,.554,.365),.04,seg=3)
            box(body,bronze,(s*1.017,1.972,z),(.019,.499,.323),.008)
            glazing(body,glass,s,1.028,1.97,z,.27,.435)
            box(body,gold,(s*1.034,2.076,z),(.026,.02,.311),.008,seg=1)
        for j in range(4):
            y = 1.072+j*.107
            path = [(0,1.005+j*.053,-3.135),(.55,1.04+j*.067,-2.975),(.8,y,-2.69),
                    (.938,y,-2.28),(.985,y,-1.76),(1.009,y+.04,2.63)]
            path_rods(body,[gold,silver,silver,gold][j],[(s*x,h,z) for x,h,z in path],.035 if j==0 else .022,14)
        for i in range(12):
            z = -1.27+i*.192
            box(body,bronze,(s*.965,1.703,z),(.067,.37,.125),.026,.36,'X')
            box(body,ice,(s*.998,1.702,z),(.028,.302,.054),.012,.36,'X')
            box(body,gold,(s*1.006,1.68,z+.057),(.028,.353,.026),.009,.36,'X',1)
        for i in range(2):
            box(body,[gold,navy][i],(.96*s,.911+.082*i,0),(.145,.079,5.23),.029)
        glazing(body,stripe,s,1.034,1.002,0,5.15,.065)
        for i in range(27):
            stud(body,silver,(s*1.033,.909,-2.46+i*.19),(s,0,0),.019)
        # Gilded V pilot, flared feet, individual rivet heads and running lamps.
        for i in range(12):
            f = (i+.5)/12
            a = (s*f*1.08,.083,-3.59+f*.8)
            b = (s*f*.89,.75,-2.98+f*.58)
            rod(plow,gold,a,b,.059,12,.032)
            rod(plow,amber,(a[0],.13,a[2]-.022),(b[0],.69,b[2]-.089),.021,8,.011)
            stud(plow,silver,(a[0],.099,a[2]-.101),(s*.5,0,-1),.025)
        for y,z,w,d in ((.09,-3.61,1.08,.8),(.76,-3.02,.91,.61)):
            rod(plow,gold,(0,y,z),(s*w,y,z+d),.078,20)
        for z,r,m in ((-2.54,.133,bronze),(-2.612,.121,gold),(-2.64,.088,amber)):
            rod(plow,m,(s*.873,.841,z+.127),(s*.873,.841,z),r,24)
        hoop(plow,silver,(s*.873,.841,-2.635),.1,.012,'Z',32,6)
        # Wing feathers sweep back from the prow jewel below the headlight.
        for i in range(4):
            a = (s*.091,.917-i*.043,-3.19)
            b = (s*(.777-.077*i),1.032-.079*i,-2.86-.058*i)
            rod(body,gold if i%2==0 else silver,a,b,.041,12,.014)
    for z,r,m in ((-3.167,.149,bronze),(-3.202,.127,gold),(-3.222,.081,ice)):
        rod(body,m,(0,.869,z+.197),(0,.869,z),r,12)
    for z,r,m in ((-3.09,.335,bronze),(-3.19,.291,gold),(-3.245,.262,silver),(-3.29,.211,amber)):
        rod(body,m,(0,1.37,z+.18),(0,1.37,z),r,64)
    for i in range(36):
        a = i*tau/36
        rod(body,gold,(.301*cos(a),1.37+.301*sin(a),-3.086),
            (.225*cos(a),1.37+.225*sin(a),-3.282),.013,8)
    for i in range(6):
        hoop(body,gold if not i else silver,(0,1.37,-3.29-i*.002),.223-.036*i,.022 if not i else .004,'Z',56,8)
    headlamp_beam()

    loft(car,navy,[(-2.1,1.27,.68,.68),(-1.92,1.31,.92,.85),(1.62,1.31,.92,.85),
                   (1.94,1.26,.87,.79),(2.14,1.18,.63,.63),(2.25,1.16,.3,.42)])
    # Observation balcony with a fluted apron and a swept dorsal crest.
    box(car,bronze,(0,.872,2.066),(1.87,.093,.603),.045)
    for j in range(-9,10):
        x = j*.082
        rod(car,gold,(x,.751,2.331),(x,.881,2.331),.026,12,.035)
    for j in range(3):
        box(car,[gold,navy,gold][j],(0,1.247+j*.159,2.379),(.431-.097*j,.14,.052),.023,seg=3)
    for j in range(-2,3):
        box(car,gold,(j*.24,2.16-.021*abs(j),0),(.08,.065,3.6),.03)
    rod(car,bronze,(0,.69,-2.5),(0,.69,-1.97),.14)
    for s in (-1,1):
        box(car,gold,(s*.91,.8,0),(.12,.27,3.88),.05)
        for j in range(7):
            z = -1.53+.51*j
            box(car,gold,(s*.913,1.56,z),(.069,.64,.433),.029)
            box(car,bronze,(s*.944,1.56,z),(.031,.585,.391),.014)
            glazing(car,glass,s,.962,1.56,z,.334,.524)
            box(car,gold,(s*.967,1.676,z),(.022,.019,.369),.007,seg=1)
            rod(car,silver,(s*.946,.891,z-.242),(s*.946,1.94,z-.242),.024,10)
            for y in (1.212,1.51,1.81):
                stud(car,gold,(s*.969,y,z-.242),(s,0,0),.024)
        glazing(car,stripe,s,.976,1.064,0,3.79,.114)
        for y in (1.24,1.57):
            path_rods(car,gold,[(s*.917,y,1.79),(s*.947,y,2.02),(s*.65,y,2.34),(0,y,2.375)],.023)
        for x,z in ((.947,2.02),(.65,2.34)):
            rod(car,silver,(s*x,.85,z),(s*x,1.578,z),.022)
        for j in range(4):
            x = .126+j*.143
            rod(car,silver,(s*x,.916,2.369),(s*x,1.566,2.369),.014,12)
            stud(car,gold,(s*x,1.57,2.369),(0,1,0),.032,12)
        for z in (-1.23,1.23):
            box(car,bronze,(s*.878,.56,z),(.108,.174,1.297),.035)
            for j in range(2):
                box(car,silver,(s*.948,.51+.079*j,z),(.054,.041,1.173-.159*j),.016)
            for sign in (-1,1):
                for j in range(6):
                    hoop(car,gold,(s*.918,.379+.05*j,z+sign*.468),.057,.012,'Y',16,6)
        # Cabin grab irons, door tread plates and cast roof ventilators.
        for z in (1.363,2.643):
            path_rods(body,gold,[(s*.983,1.087,z),(s*1.078,1.128,z),
                (s*1.078,1.91,z),(s*.97,1.96,z)],.018,14)
        for j in range(3):
            box(body,silver,(s*.95,.484+j*.144,2.372),(.254,.041,.479),.016)
        for z in (-1.18,-.91,-.64,-.37,-.1,.17,.44,.71,.98):
            box(car,bronze,(s*.629,2.083,z),(.152,.062,.176),.028)
            for j in (-1,0,1):
                box(car,gold,(s*.629,2.119,z+.046*j),(.131,.018,.025),.006,seg=1)
        rod(car,gold,(s*.57,1.792,1.831),(s*.57,1.792,2.131),.122,28)
        stud(car,rose,(s*.57,1.792,2.131),(0,0,1),.091,18)
        for j in range(3):
            rod(car,gold if j!=1 else ice,(s*(.08+j*.057),2.154,1.04),
                (s*(.08+j*.057),2.446-j*.12,2.148-j*.064),.061,14,.013)
        for z in (-1.23,1.23):
            rod(car,navy,(.67*s,.37,z),(.93*s,.37,z),.37,48)
            hoop(car,gold,(.94*s,.37,z),.285,.036,'X',40,8)
            rod(car,amber,(.93*s,.37,z),(.98*s,.37,z),.102)
        for part,z,y,x in ((body,-1.96,1.35,1.04),(car,0,1.54,.981)):
            rod(part,navy,(s*(x-.16),y,z),(s*x,y,z),.256,40)
            hoop(part,gold,(s*x,y,z),.24,.023,'X',40,8)
            for j in range(12):
                a = tau*j/12
                box(part,gold,(s*(x+.02),y+.145*cos(a),z+.145*sin(a)),(.032,.13,.029),.009,a,'X',1)
            rod(part,amber,(s*x,y,z),(s*(x+.05),y,z),.083,24)

    pivots = running_gear()
    station()
    finish("skill_phantom_express",(body,plow,lamp,wheels,car,gate),pivots)


def cast_web(name,s,z,angle):
    # Sweep a rounded, flared section between boss and rim. The narrowed
    # waist and widening roots form teardrop ports around the casting.
    rows = []
    for radius,width,depth in ((.11,.026,.029),(.15,.031,.041),(.182,.024,.038),
                               (.229,.019,.036),(.279,.025,.035),(.313,.045,.038),(.337,.073,.033)):
        row = []
        for i in range(14):
            a = tau*i/14
            t = width*math.copysign(abs(cos(a))**.56,cos(a))
            x = depth*math.copysign(abs(sin(a))**.65,sin(a))
            row.append((s*.959+x,.45+radius*cos(angle)-t*sin(angle),z+radius*sin(angle)+t*cos(angle)))
        rows.append(row)
    sweep(name,gold,rows,.17,.238)


def running_gear():
    pivots = {}
    for i,z in enumerate((-1.69,0,1.69)):
        rod(wheels,bronze,(-.92,.45,z),(.92,.45,z),.132,24)
        for s in (-1,1):
            name = 'Wheel_%d_%d'%(i,s)
            pivots[name] = (s*.92,.45,z)
            for x,r,t,m in ((.9,.377,.073,navy),(.951,.411,.039,silver),(.984,.34,.021,gold)):
                hoop(name,m,(s*x,.45,z),r,t,'X',64,10)
            for j in range(14):
                a = tau*j/14
                cast_web(name,s,z,a)
                stud(name,silver,(s*1.001,.45+.341*cos(a),z+.341*sin(a)),(s,0,0),.017)
            for j in range(9):
                a = (j-4)*.156
                box(name,bronze,(s*.977,.45+.275*cos(a),z+.275*sin(a)),(.056,.12,.053),.01,a,'X',1)
            for r,x,m in ((.156,.978,gold),(.108,1.021,silver)):
                hoop(name,m,(s*x,.45,z),r,.012,'X',40,8)
            rod(name,bronze,(s*.86,.45,z),(s*1.02,.45,z),.128,32)
            rod(name,amber,(s*1.02,.45,z),(s*1.04,.45,z),.072,24)
            link = 'Link_%d'%s
            rod(link,gold,(s*.978,.25,z),(s*1.14,.25,z),.091,24)
            stud(link,bronze,(s*1.14,.25,z),(s,0,0),.071,12)
            stud(link,silver,(s*1.172,.25,z),(s,0,0),.046,6)
    for s in (-1,1):
        link = 'Link_%d'%s
        box(link,silver,(s*1.09,.25,0),(.065,.102,3.48),.03)
        box(link,bronze,(s*1.123,.25,0),(.009,.039,3.28),.004,seg=1)
        rod(link,silver,(s*1.153,.25,0),(s*1.153,.525,-1.66),.042,12)
        rod(link,gold,(s*1.153,.525,-1.66),(s*1.153,.25,-1.69),.032,10)
        stud(link,gold,(s*1.17,.525,-1.66),(s,0,0),.069)
        box(wheels,bronze,(s*.937,.552,-2.261),(.199,.401,.52),.071,seg=3)
        for j in range(3):
            box(wheels,gold,(s*1.034,.556,-2.45+j*.177),(.048,.354,.037),.015)
    return pivots


def station():
    for s in (-1,1):
        for j in range(3):
            box(gate,[bronze,navy,gold][j],(s*1.69,.1+j*.15,0),(.46-j*.055,.2,.72-j*.09),.03)
        box(gate,navy,(s*1.704,1.465,0),(.393,2.085,.416),.041)
        for i in range(5):
            x = s*(1.564+.07*i)
            for d in (-1,1):
                rod(gate,gold if i%2==0 else silver,(x,.45,d*.203),(x,2.41,d*.203),.026,10)
        for j in range(3):
            box(gate,[gold,bronze,gold][j],(s*1.704,2.312+j*.083,0),(.412+.038*j,.086,.49+.035*j),.02,seg=1)
        for d in (-1,1):
            for j in range(4):
                y = .618+j*.127
                path_rods(gate,gold,[(s*1.532,y,d*.259),(s*1.704,y+.121,d*.259),(s*1.876,y,d*.259)],.028,8)
    for r,t,m in ((1.77,.13,bronze),(1.84,.057,gold),(1.65,.084,gold),(1.55,.039,amber),(1.47,.016,ice)):
        hoop(gate,m,(0,2.5,0),r,t,'Z',84,10,pi)
        for s in (-1,1):
            rod(gate,m,(s*r,.04,0),(s*r,2.5,0),t,20)
    for i in range(33):
        a = i*pi/32
        x,y = 1.722*cos(a),2.5+1.722*sin(a)
        box(gate,gold,(x,y,0),(.325,.123,.345),.02,a,'Z',1)
        box(gate,navy,(x,y,0),(.26,.098,.37),.01,a,'Z',1)
        for d in (-1,1):
            rod(gate,bronze,(x,y,d*.18),(x,y,d*.221),.068,12,.059)
            stud(gate,amber,(x,y,d*.22),(0,0,d),.048,12)
    # Double-faced station clock, radial crown and stepped shoulders.
    for s in (-1,1):
        for i in range(4):
            box(gate,gold,(s*(.196+i*.139),4.148-.094*i,0),(.128,.613-.085*i,.43),.031)
    for i in range(17):
        a = i*pi/16
        length = .21 if i%2 else .364-.131*abs(cos(a))
        rod(gate,gold,(.286*cos(a),4.223+.286*sin(a),0),
            ((.28+length)*cos(a),4.223+(.28+length)*sin(a),0),.052,8,.009,False)
    rod(gate,navy,(0,4.223,-.271),(0,4.223,.271),.328,64)
    for d in (-1,1):
        for r,t,m in ((.318,.036,gold),(.273,.01,ice),(.206,.007,silver)):
            hoop(gate,m,(0,4.223,d*.275),r,t,'Z',56,8)
        for j in range(12):
            a = tau*j/12
            box(gate,amber,(.241*cos(a),4.223+.241*sin(a),d*.283),(.048,.021,.024),.006,a,'Z',1)
        for a,r in ((pi*.22,.199),(pi*.834,.146)):
            rod(gate,gold,(0,4.223,d*.302),(d*r*cos(a),4.223+r*sin(a),d*.302),.019,10,.009)
        stud(gate,amber,(0,4.223,d*.302),(0,0,d),.036,12)


if __name__ == '__main__':
    streamliner()

