"""Blender 5.3 -b --factory-startup -P scripts/blender/skill_typhoon_drones.py

The prism builder also imports the surface, sweep and GLB verification helpers.
All geometry here is Z up with the camera looking along +Y.
"""
from math import cos, sin, tau, pi, isfinite
from pathlib import Path
from time import perf_counter
import json
import struct

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector, geometry

OUT = Path(__file__).resolve().parents[2] / "assets/props/skills"
I = Matrix.Identity(3)
front = Matrix.Rotation(pi/2, 3, 'X')
materials, verts, faces, slots, uvs, parts = [], [], [], [], [], []
maps = {}
charts = []
chart_uvs = []


def image(name, channels, data=False):
    size = channels[0].shape[0]
    img = bpy.data.images.new(name, size, size, alpha=False)
    if data:
        img.colorspace_settings.name = "Non-Color"
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[:, :, :3] = np.stack(channels, axis=-1).clip(0, 1)
    img.pixels.foreach_set(rgba.ravel())
    img.update()
    img.pack()
    maps[name] = img


def relief(height):
    dx = np.roll(height,1,1) - np.roll(height,-1,1)
    dy = np.roll(height,1,0) - np.roll(height,-1,0)
    norm = .5 / np.sqrt(1 + dx*dx + dy*dy)
    return [.5+dx*norm, .5+dy*norm, .5+norm]


def bullion(u,v):
    # Periodic lathe tracks with independently fading hairlines. The same
    # grooves drive tangent-space slopes and roughness across all three props.
    rng = np.random.default_rng(115)
    fine, broad = rng.uniform(-1,1,(2,len(v),1))
    fade = .5 + .5*np.cos(tau*3*u)
    grain = fine*fade + broad*(1-fade)
    grain += .36*np.sin(tau*(287*v+u)) + .2*np.sin(tau*(91*v-2*u))
    cut = np.sin(tau*2*(u+v))*np.sin(tau*2*(u-v))
    line = np.exp(-np.square(cut/.046))
    lip = np.exp(-np.square((abs(cut)-.105)/.032))
    value = 1 + .025*grain - .19*line + .032*lip
    albedo = [c*value for c in (.96,.78,.38)]
    normal = relief(.072*grain - .31*line + .095*lip)
    rough = np.clip(.15+.026*grain+.057*line-.037*lip,26/255,56/255)
    # AO needs its own non-repeating UV set. Leave red neutral on tiled maps.
    orm = [np.ones_like(u),rough,np.full_like(u,.94)]
    return albedo,normal,orm


def surfaces(prism=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    v, u = (np.indices((1024,1024)) + .5)/1024
    albedo,normal,orm = bullion(u,v)
    image("Spun brass",albedo)
    image("Bullion hairlines",normal,True)
    image("Brushed",orm,True)

    # Engine-turned enamel under a smooth coat. Differentiating at 1K
    # needs twice the height of the old 512px panel to retain bevel slopes.
    wave = np.cos(tau*(6*u + .7*np.sin(tau*4*v)))
    cut = abs(np.sin(tau*2*(u+v))*np.sin(tau*2*(u-v)))
    line = np.exp(-np.square(cut/.052))
    inlay = np.exp(-np.square((cut-.18)/.038))
    x, y = abs(u-.5), abs(v-.5)
    seam = np.exp(-np.square((np.maximum(x,y)-.47)/.004))
    stud = np.hypot(x-.433,y-.433)
    height = (2.1*np.exp(-np.square(stud/.014)) - .85*np.exp(-np.square((stud-.02)/.003))
              - 1.2*seam - .24*line + .095*inlay)
    image("Repousse panel normal",relief(height),True)
    enamel = .9 + .055*wave + .065*inlay + .13*height - .23*line
    color = (.042,.216,.655) if prism else (.018,.515,.318)
    image("Vitreous enamel", [c*enamel for c in color])
    rough = .135 + .015*wave + .047*line + .06*seam - .023*inlay
    image("Lacquer",[np.ones_like(u),rough,np.full_like(u,.32)],True)
    pulse = .72 + .215*line + .09*inlay + .055*wave
    image("Spectral tracery", [pulse*.09, pulse*(.87 if prism else 1), pulse*(1 if prism else .83)])
    if prism:
        # Sapphire table, violet and cyan flashes. The thin-film extension
        # adds view-dependent interference where the viewer supports it.
        phase = np.sin(tau*(u + 2*v + .048*wave))
        image("Dichroic facets", [.055+.55*np.maximum(phase,0)**2,
              .13+.77*np.minimum(phase,0)**2, .98-.093*line])


def finish(name, rgb, metal=.8, rough=.24, glow=0, texture=None, alpha=1):
    mat = bpy.data.materials.new(name)
    mat.use_backface_culling = True
    tree = mat.node_tree
    shader = tree.nodes.get("Principled BSDF")
    s = shader.inputs
    s["Base Color"].default_value = (*rgb, 1)
    s["Metallic"].default_value = metal
    s["Roughness"].default_value = rough
    s["Emission Strength"].default_value = glow
    if alpha < 1:
        s["Alpha"].default_value = alpha
        mat.surface_render_method = 'BLENDED'
    if glow:
        s["Emission Color"].default_value = (*rgb, 1)

    def sampler(label, y):
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.image = maps[label]
        tex.location = (-850, y)
        return tex.outputs["Color"]

    if texture:
        if texture != "Spectral tracery":
            tree.links.new(sampler(texture, 490), s["Base Color"])
        else:
            tree.links.new(sampler(texture, 490), s["Emission Color"])
        if texture == "Dichroic facets":
            s["IOR"].default_value = 2.417
            s["Specular IOR Level"].default_value = .46
            s["Thin Film Thickness"].default_value = 425
            s["Thin Film IOR"].default_value = 1.46
        if texture in ("Spun brass","Vitreous enamel"):
            enamel = texture == "Vitreous enamel"
            split = tree.nodes.new("ShaderNodeSeparateColor")
            split.location = (-450,80)
            tree.links.new(sampler("Lacquer" if enamel else "Brushed",80),split.inputs[0])
            tree.links.new(split.outputs[1],s["Roughness"])
            tree.links.new(split.outputs[2],s["Metallic"])
            if enamel:
                s["Coat Weight"].default_value = 1
                s["Coat Roughness"].default_value = .04
            else:
                s["Anisotropic"].default_value = .42
            label = "Repousse panel normal" if enamel else "Bullion hairlines"
            normal = tree.nodes.new("ShaderNodeNormalMap")
            normal.location = (-440,-300)
            tree.links.new(sampler(label,-300), normal.inputs["Color"])
            tree.links.new(normal.outputs[0], s["Normal"])
    materials.append(mat)
    return len(materials)-1


def spin(a):
    return Matrix.Rotation(a, 3, 'Z')


def chart(coords):
    # One rectangle per sweep, end cap or cut facet, in physical units.
    xy = np.asarray(coords)
    size = np.ptp(xy, axis=0)
    assert np.all(size > 0)
    charts.append((len(chart_uvs),len(xy),size))
    chart_uvs.extend((xy-xy.min(axis=0))/size)


def shell(rows, mat, loop=False, repeat=(1,1), trim=None):
    # Sweep UVs follow each profile and split only along the closing seam.
    n, k, base = len(rows[0]), len(rows), len(verts)
    for row in rows:
        verts.extend(row)
    end = k if loop else k-1
    # Follow mean arc length on both axes so a thin lip gets its own texels.
    grid = np.asarray(rows)
    xstep = np.linalg.norm(np.roll(grid,-1,axis=1)-grid,axis=2).mean(axis=0)
    ystep = np.linalg.norm(np.roll(grid,-1,axis=0)-grid,axis=2).mean(axis=1)[:end]
    xs, ys = np.r_[0,xstep.cumsum()], np.r_[0,ystep.cumsum()]
    strip = []
    for j in range(end):
        a, b = base+j*n, base+(j+1)%k*n
        y, yy = j*repeat[1]/end, (j+1)*repeat[1]/end
        for i in range(n):
            q = (i+1)%n
            faces.append((a+i, a+q, b+q, b+i))
            slots.append(trim.get(i,mat) if trim else mat)
            x, xx = i*repeat[0]/n, (i+1)*repeat[0]/n
            uvs.extend([(x,y),(xx,y),(xx,yy),(x,yy)])
            strip.extend([(xs[i],ys[j]),(xs[i+1],ys[j]),(xs[i+1],ys[j+1]),(xs[i],ys[j+1])])
    chart(strip)
    if not loop:
        # Keep the end caps connected for outward winding on mirrored parts.
        for indices in [range(base+n-1,base-1,-1),range(b,b+n)]:
            pts = [verts[i] for i in indices]
            normal = geometry.normal(pts)
            axis = max(range(3), key=lambda i: abs(normal[i]))
            faces.append(tuple(indices))
            slots.append(mat)
            uvs.extend(tuple(p[i]*2.5 for i in range(3) if i != axis) for p in pts)
            # Broad flat caps are mostly buried inside their housings.
            # Reserve full density for the rolled lips and swept detail.
            chart(np.asarray(uvs[-len(pts):])/5)


def turn(profile, mat, pos=(0,0,0), rot=I, n=64, loop=False, repeat=(1,1)):
    shell([[Vector(pos)+rot@Vector((r*cos(i*tau/n),r*sin(i*tau/n),z))
            for i in range(n)] for r,z in profile],mat,loop,repeat)


def ring(r,z,w,mat,pos=(0,0,0),rot=I,n=64,steps=8):
    turn([(r+w*cos(i*tau/steps),z+w*sin(i*tau/steps)) for i in range(steps)],
         mat,pos,rot,n,True,(max(1,round(6*r)),1))


def disc(r,z,h,mat,pos=(0,0,0),rot=I,n=32):
    turn([(r*.91,z-h),(r,z-h*.65),(r,z+h*.65),(r*.91,z+h)],mat,pos,rot,n)


def tube(path, r, mat, n=8):
    path = list(map(Vector,path))
    rows = []
    for i,p in enumerate(path):
        tangent = (path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        if i == 0:
            u = tangent.orthogonal().normalized()
        v = tangent.cross(u).normalized()
        u = v.cross(tangent)
        width = r[i] if isinstance(r,list) else r
        rows.append([p + width*(cos(j*tau/n)*u + sin(j*tau/n)*v) for j in range(n)])
    shell(rows,mat)


def bezier(points, steps=12):
    a,b,c,d = map(Vector,points)
    return [a*(1-t)**3 + b*(3*t*(1-t)**2) + c*(3*t*t*(1-t)) + d*t**3
            for t in (i/steps for i in range(steps+1))]


def seal(name, godot=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x,-z,y) for x,y,z in verts] if godot else verts, [], faces)
    used = sorted(set(slots))
    for index in used:
        mesh.materials.append(materials[index])
    mesh.polygons.foreach_set("material_index", [used.index(i) for i in slots])
    layer = mesh.uv_layers.new(name="Machined")
    layer.data.foreach_set("uv", np.asarray(uvs,dtype=np.float32).ravel())
    bpy.context.collection.objects.link(bpy.data.objects.new(name,mesh))
    parts.append(name)
    for data in (verts,faces,slots,uvs):
        data.clear()


def pack_charts(size):
    # Pack tall rectangles first. Each has two texels of bake dilation and
    # another texel of clearance on each side, independent of chart scale.
    sizes = np.array([size for _,_,size in charts])
    rotate = sizes[:,0] > sizes[:,1]
    sizes[rotate] = sizes[rotate,::-1]
    order = np.argsort(-sizes[:,1],kind="stable")
    low, high = 0, size / sizes.max()
    for _ in range(14):
        scale = (low + high)/2
        dims = np.maximum(3,np.ceil(sizes*scale)).astype(int)
        origins = np.empty_like(dims)
        x = y = row = 0
        for i in order:
            w,h = dims[i]+6
            if x+w > size:
                x,y,row = 0,y+row,0
            if y+h > size:
                high = scale
                break
            origins[i] = (x+3,y+3)
            row = max(row,h)
            x += w
        else:
            low = scale
            packed = origins,dims
    assert low > 0
    origins,dims = packed
    atlas = np.array(chart_uvs)
    for i,(start,count,_) in enumerate(charts):
        xy = atlas[start:start+count]
        if rotate[i]:
            xy[:] = xy[:,::-1].copy()
        xy[:] = (origins[i]+xy*dims[i])/size
    print("AO atlas",len(charts),"charts at",round(low),"texels/unit")
    offset = 0
    for name in parts:
        mesh = bpy.data.objects[name].data
        end = offset+len(mesh.loops)
        mesh.uv_layers.new(name="Occlusion").data.foreach_set(
            "uv",atlas[offset:end].astype(np.float32).ravel())
        offset = end
        prepare_mesh(mesh)
    assert offset == len(atlas)


def prepare_mesh(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    for face in bm.faces:
        face.smooth = len(face.verts) == 4
    for edge in bm.edges:
        edge.smooth = edge.calc_face_angle(0) < .68
    curvature = bm.verts.layers.float.new("Curvature")
    for vertex in bm.verts:
        angles = [e.calc_face_angle_signed(0) for e in vertex.link_edges]
        vertex[curvature] = max(angles) + min(angles)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts)>4])
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    assert not mesh.validate(),mesh.name


def bake_devices(scene):
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for backend in ("OPTIX","CUDA"):
        try:
            prefs.compute_device_type = backend
            devices = prefs.get_devices_for_type(backend)
            gpus = [d for d in devices if d.type == backend]
            if not gpus:
                continue
            best = next((d for d in gpus if "5070 Ti" in d.name),gpus[0])
            for device in devices:
                device.use = device == best
            scene.cycles.device = 'GPU'
        except (TypeError,RuntimeError) as exc:
            print(backend,exc)
            continue
        yield backend+" "+best.name
    scene.cycles.device = 'CPU'
    yield "CPU"


def bake_ao(size):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 64
    scene.cycles.use_adaptive_sampling = False
    scene.world = bpy.data.worlds.new("Workshop")
    scene.world.light_settings.distance = .095
    ao = bpy.data.images.new("Cast occlusion",size,size,alpha=False,float_buffer=True)
    ao.colorspace_settings.name = "Non-Color"
    for name in parts:
        obj = bpy.data.objects[name]
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        obj.data.uv_layers["Occlusion"].active_render = True
        obj.data.uv_layers.active_index = 1
    for mat in materials:
        tree = mat.node_tree
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.image = ao
        tex.location = (-850,-690)
        tree.nodes.active = tex
    for device in bake_devices(scene):
        start = perf_counter()
        try:
            result = bpy.ops.object.bake(type='AO',target='IMAGE_TEXTURES',margin=2,
                margin_type='EXTEND',use_clear=True,uv_layer="Occlusion")
            if 'FINISHED' in result:
                print(f"Cycles AO {device}, {scene.cycles.samples} samples in {perf_counter()-start:.2f}s")
                break
        except RuntimeError as exc:
            print(device,exc)
    else:
        raise RuntimeError("Cycles AO bake failed on all devices")
    rgba = np.empty((size,size,4),dtype=np.float32)
    ao.pixels.foreach_get(rgba.ravel())
    pixels = rgba[:,:,0].copy()
    assert np.isfinite(pixels).all() and np.ptp(pixels) > .5
    # Soften individual Monte Carlo samples within the dilated border.
    for axis in (0,1):
        pixels = (.68*pixels+.16*np.roll(pixels,1,axis)+.16*np.roll(pixels,-1,axis))
    for name in parts:
        mesh = bpy.data.objects[name].data
        patina(mesh,pixels)
        mesh.uv_layers.active_index = 0
        mesh.uv_layers[0].active_render = True
    # A small floor preserves readable detail inside even the deepest cuts.
    value = np.round(48*(.13+.87*pixels**1.18))/48
    image_ao = bpy.data.images.new("Foundry AO",size,size,alpha=False)
    image_ao.colorspace_settings.name = "Non-Color"
    rgba[:,:,:3] = value[:,:,None]
    image_ao.pixels.foreach_set(rgba.ravel())
    image_ao.update()
    image_ao.pack()
    maps[image_ao.name] = image_ao
    group = bpy.data.node_groups.new("glTF Material Output","ShaderNodeTree")
    group.interface.new_socket(name="Occlusion",in_out='INPUT',socket_type='NodeSocketFloat')
    if "Dichroic facets" in maps:
        # Blender's exporter requires both sockets to emit KHR_materials_iridescence.
        for name in ("Iridescence Factor","Iridescence Thickness Minimum"):
            group.interface.new_socket(name=name,in_out='INPUT',socket_type='NodeSocketFloat')
    for mat in materials:
        tree = mat.node_tree
        tex = tree.nodes.active
        tex.image = image_ao
        uv = tree.nodes.new("ShaderNodeUVMap")
        uv.uv_map = "Occlusion"
        uv.location = (-1100,-690)
        output = tree.nodes.new("ShaderNodeGroup")
        output.node_tree = group
        output.name = group.name
        output.location = (-430,-690)
        if mat.name == "Dichroic quartz":
            output.inputs["Iridescence Factor"].default_value = .86
            output.inputs["Iridescence Thickness Minimum"].default_value = 100
        tree.links.new(uv.outputs["UV"],tex.inputs["Vector"])
        tree.links.new(tex.outputs["Color"],output.inputs["Occlusion"])


def takes_patina(mat):
    # Keep emissive inlays, transparent lenses and platinum dial marks clean.
    inputs = mat.node_tree.nodes["Principled BSDF"].inputs
    return (inputs["Emission Strength"].default_value == 0 and
            inputs["Alpha"].default_value == 1 and mat.name != "Platinum")


def patina(mesh,pixels):
    # Tint recessed corners in linear light. Signed dihedrals protect proud
    # arrises, and the baked contact term picks up separate intersecting parts.
    n = len(mesh.loops)
    uv = np.empty((n,2),np.float32)
    mesh.uv_layers["Occlusion"].data.foreach_get("uv",uv.ravel())
    x,y = (uv*pixels.shape[0]).astype(int).T
    idx = np.empty(n,np.int32)
    mesh.loops.foreach_get("vertex_index",idx)
    curvature = mesh.attributes["Curvature"]
    angles = np.empty(len(mesh.vertices),np.float32)
    curvature.data.foreach_get("value",angles)
    mesh.attributes.remove(curvature)
    shade = np.clip(.08+.78*(1-pixels[y,x])-.45*angles[idx],0,1)
    colors = np.ones((n,4),np.float32)
    tints = np.array([((.65,.34,.48) if "enamel" in m.name else (.39,.58,.72))
                      if takes_patina(m) else (0,0,0) for m in mesh.materials])
    if not tints.any():
        return
    indices = np.empty(len(mesh.polygons),np.int32)
    lengths = np.empty_like(indices)
    mesh.polygons.foreach_get("material_index",indices)
    mesh.polygons.foreach_get("loop_total",lengths)
    colors[:,:3] -= shade[:,None]*tints[np.repeat(indices,lengths)]
    attr = mesh.color_attributes.new(name="Patina",type='BYTE_COLOR',domain='CORNER')
    attr.data.foreach_set("color",colors.ravel())


def export(file,expected_counts,ao_size):
    pack_charts(ao_size)
    bake_ao(ao_size)
    path = OUT / (file+".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_yup=True,
                              export_apply=True, export_materials='EXPORT', export_tangents=True,
                              export_vertex_color='ACTIVE',export_all_vertex_colors=False)
    raw = path.read_bytes()
    meta = json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])
    assert sorted(n["name"] for n in meta["nodes"]) == sorted(expected_counts)
    assert all("bufferView" in img and img["mimeType"]=="image/png" for img in meta["images"])
    assert len(meta["images"]) == len(maps)
    print("Packed PNGs",[(i["name"],meta["bufferViews"][i["bufferView"]]["byteLength"]) for i in meta["images"]])
    assert len(meta["materials"]) == len(materials)
    for mat in meta["materials"]:
        extensions = mat.get("extensions",{})
        pbr = mat["pbrMetallicRoughness"]
        if mat["name"] == "Dichroic quartz":
            assert extensions["KHR_materials_iridescence"]["iridescenceFactor"] > .8
            assert abs(extensions["KHR_materials_ior"]["ior"]-2.417) < 1e-5
            assert abs(pbr["roughnessFactor"]-.04) < 1e-5
        if "enamel" in mat["name"]:
            coat = extensions["KHR_materials_clearcoat"]
            assert coat["clearcoatFactor"] == 1 and abs(coat["clearcoatRoughnessFactor"]-.04) < 1e-5
        if "brass" in mat["name"] or "enamel" in mat["name"]:
            assert "normalTexture" in mat and "metallicRoughnessTexture" in pbr and "baseColorTexture" in pbr
        if "KHR_materials_emissive_strength" in extensions:
            assert 3.399 <= extensions["KHR_materials_emissive_strength"]["emissiveStrength"] <= 4.8
        info = mat["occlusionTexture"]
        assert info["texCoord"] == 1 and info.get("strength",1) > 0
        img = meta["images"][meta["textures"][info["index"]]["source"]]
        assert img["name"] == "Foundry AO" and meta["bufferViews"][img["bufferView"]]["byteLength"] > 0
    print("Verified occlusionTexture on",len(materials),"materials using TEXCOORD_1")
    for mesh in meta["meshes"]:
        for prim in mesh["primitives"]:
            assert {"POSITION","NORMAL","TEXCOORD_0","TEXCOORD_1","TANGENT"} <= prim["attributes"].keys()
            mat = meta["materials"][prim["material"]]
            if takes_patina(bpy.data.materials[mat["name"]]):
                assert "COLOR_0" in prim["attributes"],mat["name"]
    sizes = {name:tuple(img.size) for name,img in maps.items()}
    assert all(size == ((ao_size,)*2 if key=="Foundry AO" else (1024,1024))
               for key,size in sizes.items())
    print("TEXTURES",sizes)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path), merge_vertices=False)
    images = [img for img in bpy.data.images if img.type == "IMAGE"]
    assert len(images) == len(maps)
    assert {i.name:tuple(i.size) for i in images if i.packed_file} == sizes
    pixels = np.empty(ao_size*ao_size*4,np.float32)
    bpy.data.images["Foundry AO"].pixels.foreach_get(pixels)
    ao = pixels[::4].reshape(ao_size,ao_size)
    assert np.isfinite(ao).all() and np.ptp(ao) > .5
    counts = {}
    for obj in bpy.context.scene.objects:
        assert obj.type == 'MESH' and obj.matrix_world == Matrix.Identity(4)
        mesh = obj.data
        mesh.calc_loop_triangles()
        assert all(isfinite(x) for v in mesh.vertices for x in v.co)
        assert all(.999 < n.vector.length < 1.001 for n in mesh.corner_normals)
        assert len(mesh.uv_layers) == 2
        uv = mesh.uv_layers[0].data
        coords = np.empty((len(mesh.loops),2),np.float32)
        mesh.uv_layers[1].data.foreach_get("uv",coords.ravel())
        assert np.all((coords > 0) & (coords < 1))
        x,y = (coords*ao_size).astype(int).T
        assert np.ptp(ao[y,x]) > .35, obj.name
        assert len(uv)==len(mesh.loops) and all(isfinite(x) for p in uv for x in p.uv)
        for tri in mesh.loop_triangles:
            a,b,c = [uv[i].uv for i in tri.loops]
            assert tri.area > 1e-11 and abs((b-a).cross(c-a)) > 1e-12, (obj.name,tri.index,tri.area,a,b,c)
        low = min(v.co.z for v in mesh.vertices)
        if obj.name == "GroundPedestal":
            assert low == 0.0
        counts[obj.name] = len(mesh.loop_triangles)
        print("CHECK",obj.name,counts[obj.name],"Y min",round(low,5),"UVs",len(uv))
    total = sum(counts.values())
    assert counts == expected_counts and len(raw)<16_000_000, (counts,len(raw))
    print("VERIFIED",bpy.app.version_string,file,total,"triangles",len(raw),"bytes")

def panel(points, y, width, mat, rot=I):
    cx,cz = [sum(axis)/len(points) for axis in zip(*points)]
    shell([[rot@Vector((cx+(x-cx)*s,y+d*width,cz+(z-cz)*s)) for x,z in points]
           for d,s in [(-1,.91),(-.86,.97),(-.55,1),(.55,1),(.86,.97),(1,.91)]],mat)


def hull():
    # A slim luminous rotor drum behind the open louvres, with two separate
    # fluted enamel fairings. Keep the core inset so the ribs cast real shadows.
    profile = [(.18,-.36),(.32,-.321),(.427,-.269),(.488,-.222),(.527,-.164),
               (.535,-.131),(.529,-.108),(.484,-.094),(.476,-.08),(.476,.068),
               (.487,.08),(.535,.093),(.544,.11),(.529,.152),(.49,.211),
               (.429,.265),(.361,.303),(.284,.325),(.19,.332)]
    shell([[Vector(((r+.006*cos(24*a))*cos(a),(r+.006*cos(24*a))*sin(a),z))
            for a in (tau*i/192 for i in range(192))] for r,z in profile],green,repeat=(12,2))
    disc(.49,-.007,.085,black,n=96)
    for z,r,w,m in [(-.255,.45,.022,brass),(-.17,.52,.014,gold),(-.112,.535,.012,brass),
                    (.094,.54,.017,brass),(.128,.54,.007,gold),(.221,.482,.011,gold),
                    (.28,.405,.017,brass),(.318,.31,.009,gold),(.336,.212,.01,aqua)]:
        ring(r,z,w,m,n=96)
    for z in (-.066,-.022,.022,.066):
        ring(.496,z,.012,aqua,n=88)
    for i in range(24):
        a = spin(i*tau/24)
        if 2 <= i <= 22:
            panel([(-.027,-.111),(.027,-.111),(.017,.08),(0,.107),(-.017,.08)],-.535,.02,brass,a)
            panel([(-.009,-.083),(.009,-.083),(.005,.07),(-.005,.07)],-.555,.004,black,a)
            for z in (-.088,.071):
                disc(.010,.56,.006,gold,a@Vector((0,0,z)),a@front,10)
            for j in range(3):
                z = -.056+j*.047
                panel([(.017,z),(.123,z+.015),(.123,z+.026),(.017,z+.011)],-.516,.012,copper,a)
        tube([a@Vector((0,-r,z)) for r,z in [(.545,.116),(.524,.166),(.493,.21),
              (.45,.248),(.409,.274),(.356,.305),(.295,.323),(.215,.334)]],.006,gold)
        if i%3 == 0:
            # Slanted exhaust bells with rolled lip, dark bore and ion throat.
            p = a@Vector((0,-.417,-.208))
            tilt = a@Matrix.Rotation(2.52,3,'X')
            turn([(.042,0),(.059,.036),(.05,.075),(.072,.14),(.073,.152),
                  (.068,.158),(.057,.158),(.054,.143),(.037,.096),(.033,.06)],brass,p,tilt,28,True)
            disc(.045,.10,.004,black,p,tilt,24)
            ring(.035,.114,.007,aqua,p,tilt,24)
            ring(.054,.064,.007,copper,p,tilt,24)
            for s in (-1,1):
                tube(bezier([a@Vector((s*x,-r,z)) for x,r,z in
                    [(.029,.455,-.248),(.049,.61,-.199),(.087,.604,-.13),(.117,.51,-.12)]]),
                    .012,copper,10)
    turn([(.154,.324),(.155,.35),(.138,.368),(.12,.374),(.12,.42)],black)
    ring(.138,.37,.009,amber)
    seal("DroneHull")


def optic():
    eye = Vector((0,-.48,.007))
    turn([(.199,-.035),(.235,.041),(.24,.061),(.24,.092),(.228,.116),
          (.211,.132),(.194,.166),(.17,.19)],brass,eye,front,88)
    disc(.178,.189,.013,black,eye,front,72)
    for r,z,w,m in [(.236,.059,.009,copper),(.235,.094,.009,gold),(.217,.13,.01,black),
                    (.196,.166,.009,amber),(.177,.192,.011,gold),(.15,.203,.006,copper),
                    (.088,.217,.005,gold),(.075,.222,.004,aqua)]:
        ring(r,z,w,m,eye,front,72)
    for i in range(32):
        a = tau*i/32
        p = eye+front@Vector((.162*cos(a),.162*sin(a),0))
        disc(.007,.205,.004,gold if i%4 else aqua,p,front,10)
    for i in range(12):
        # Offset the inner end of each iris leaf by almost a full tooth.
        rows = []
        for j in range(8):
            t = j/7
            r = .148-.06*t
            a = i*tau/12 + .48*t + .1*t*t
            rows.append([eye+front@Vector((r*cos(a+u),r*sin(a+u),.208+.007*t+d))
                         for u,d in [(0,0),(.50,0),(.51,.002),(.50,.005),(.02,.005),(0,.004)]])
        shell(rows,brass if i%2 else copper,trim={4:gold})
    turn([(.078,.218),(.073,.231),(.064,.241),(.052,.248),(.036,.253),(.018,.255)],gem,eye,front,64)
    disc(.034,.253,.003,black,eye,front,48)
    ring(.032,.256,.0028,aqua,eye,front,48)
    disc(.012,.257,.002,aqua,eye,front,32)
    turn([(.078,.219),(.072,.239),(.059,.253),(.039,.262),(.021,.266),(.009,.267)],glass,eye,front,64)
    for i in range(4):
        rot = front@spin(i*pi/2)
        tube([eye+rot@Vector((r,0,z)) for r,z in [(.023,.267),(.043,.262),(.059,.254)]],.002,aqua)
    seal("OpticEye")


def rotors():
    for upper,count,z,outer in [(True,6,.44,.52),(False,8,-.38,.405)]:
        sign = 1 if upper else -1
        ring(outer,z,.032,brass,n=112,steps=10)
        ring(outer,z+sign*.029,.008,amber if upper else aqua,n=112)
        ring(outer-.024,z,.011,gold,n=96)
        disc(.112,z,.061,brass,n=48)
        disc(.079,z+sign*.063,.018,green if upper else aqua,n=48)
        ring(.079,z+sign*.073,.006,gold)
        for i in range(count):
            rows = []
            for j in range(25):
                t = j/24
                r = .078+(outer-.096)*t
                w = (.021+.082*sin(t*1.6))*(1 if upper else .69)
                a = spin(tau*i/count+sign*(.14*t+.48*t*t))
                # Cambered airfoil with a rounded nose and thin trailing edge.
                rows.append([a@Vector((r,sign*w*u,z+v*.014+u*(.03-.016*t)))
                             for u,v in [(-1,0),(-.96,-.45),(-.81,-.76),(-.49,-.93),
                                   (.12,-.72),(.78,-.25),(1,-.06),(1,.07),(.75,.36),
                                   (.21,.87),(-.35,1),(-.71,.84),(-.93,.49)]])
            shell(rows,green if upper else brass,trim={0:gold,1:gold,11:gold,12:gold,6:copper})
            a = spin(tau*i/count)
            disc(.011,z+sign*.066,.006,gold,a@Vector((.096,0,0)),n=12)
        if not upper:
            for r,h,m in [(.32,-.427,black),(.30,-.442,aqua),(.255,-.459,gold),(.224,-.47,aqua)]:
                ring(r,h,.015,m,n=80)
        seal("RotorUpper" if upper else "RotorLower")


def wings():
    for s in (-1,1):
        pivot = Vector((s*.555,0,0))
        disc(.147,0,.127,black,pivot,front,48)
        disc(.125,.124,.029,brass,pivot,front,48)
        disc(.085,.154,.011,green,pivot,front,40)
        disc(.045,.165,.008,aqua,pivot,front,12)
        ring(.091,.158,.006,gold,pivot,front,40)
        for j in range(8):
            a = tau*j/8
            disc(.009,.154,.005,gold,pivot+Vector((.109*cos(a),0,.109*sin(a))),front,10)
        for i in range(4):
            tip,h = 1.115-i*.095,.29-i*.125
            p = Vector((s*.59,0,.005-i*.071))
            d = Vector((s*(tip-.59),0,h-p.z))
            def vane(t,v,y):
                return p+d*t+Vector((-s*v*.38,y,v))
            rows = []
            for j in range(15):
                t = j/14
                w = (.051+.011*sin(t*pi))*(1-.95*t**5)
                rows.append([vane(t,w*v,y) for v,y in
                    [(-1,-.025),(-.92,-.038),(-.76,-.042),(-.57,-.03),(.57,-.03),
                     (.76,-.042),(.92,-.038),(1,-.025),(1,.075),(.82,.09),(-.8,.09),(-1,.075)]])
            shell(rows,brass,trim={1:gold,3:green,5:gold,9:green})
            tube([vane(t,0,-.032) for t in (.11,.62,.91)],.005,aqua if i%2==0 else amber)
            for sign in (-1,1):
                tube(bezier([vane(.13,0,-.039),vane(.32,sign*.04,-.039),
                             vane(.54,sign*.019,-.039),vane(.85,0,-.039)]),.0036,gold)
    seal("SideWings")


def crown():
    halo = Vector((0,.34,.458))
    for r,w,m in [(.267,.016,brass),(.247,.006,amber),(.205,.009,gold)]:
        ring(r,0,w,m,halo,front,80)
    for i in range(-7,8):
        a = i*pi/15
        length = .47 if i==0 else (.395 if i%2==0 else .324)
        def ray(x,z,y=.34):
            return Vector((x*cos(a)+z*sin(a),y,.458+z*cos(a)-x*sin(a)))
        for sign in (-1,1):
            tube(bezier([ray(0,.19),ray(sign*.047,.24),ray(sign*.024,.291),ray(0,length)]),
                 .007,gold)
        panel([(p.x,p.z) for p in (ray(0,.208),ray(.018,.262),
               ray(0,length-.02),ray(-.018,.262))],.34,.01,green if i%2==0 else brass)
        p = ray(0,.265)
        disc(.022,.017,.01,brass,p,front,16)
        turn([(.017,.025),(.017,.029),(.01,.039)],gem if i%2 else aqua,p,front,8)
        if i%2==0:
            disc(.012,0,.012,amber,ray(0,length),front,12)
    seal("RoyalCrown")


if __name__ == "__main__":
    surfaces()
    brass = finish("Satin brushed brass",(.96,.78,.38),texture="Spun brass")
    copper = finish("Rose copper",(.56,.145,.045),.91,.265)
    gold = finish("Burnished edges",(.96,.78,.38),.94,.115)
    green = finish("Peacock enamel",(.008,.135,.092),texture="Vitreous enamel")
    black = finish("Obsidian",(.006,.012,.022),.56,.28)
    aqua = finish("Ion glass",(.008,.52,.37),.12,.075,4.4,"Spectral tracery")
    amber = finish("Sun filament",(1,.395,.026),.22,.14,3.4)
    gem = finish("Cut beryl",(.006,.74,1),.18,.04,4.65)
    glass = finish("Sapphire lens",(.045,.37,.52),.15,.04,alpha=.24)
    hull()
    optic()
    rotors()
    wings()
    crown()
    export("skill_typhoon_drones",{"DroneHull":56436,"OpticEye":17832,"RotorLower":18376,
                                   "RotorUpper":11780,"RoyalCrown":13784,"SideWings":11296},ao_size=2048)

