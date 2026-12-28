"""Blender 5.3: blender -b --factory-startup --python-exit-code 1 -P scripts/props/build_fight_offers.py

Append -- --render to also make the two card proofs. Model in millimetres,
Godot axes (+Y up, +Z front), with the same tooling as the guest keys.
"""
import sys
from math import cos, sin, pi, radians
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector as V

ROOT = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "scripts/blender"))
from room_keys_and_juices import Jewel, O, X, Y, Z, SIDES, angles, radial, finish

GOLD = finish("Gilded lip", "FFDE8C", .60, .23)
BRASS = finish("Hotel brass", "E89B3C", .62, .29)
BRONZE = finish("Aged recesses", "883D21", .52, .37)
INK = finish("Peacock enamel", "064454", .24, .21)
JADE = finish("Cut jade", "04B29F", .24, .18)


def tonic(k):
    glass = finish("Cut honey crystal", "F69934", .18, .13, alpha=.22)
    glass.surface_render_method = 'BLENDED'
    glass.use_backface_culling = True
    nectar = finish("Sun tonic", "FF6802", .16, .16, .68)
    syrup = finish("Burnt sugar", "CC3305", .15, .19)
    light = finish("Lemon highlights", "FFEAAC", .14, .18)

    # A broad, flat front panel between cut corners. Each row is height,
    # half-width and half-depth. Keep the inner fill opaque for Godot.
    cut = [(x*s, z*t) for s,t in [(1,1),(1,-1),(-1,-1),(-1,1)]
           for x,z in ([(.50,1),(.84,.76),(1,.35)] if s==t else
                       [(1,.35),(.84,.76),(.50,1)])]

    def decanter(rows, mat, loop=False):
        k.loft([[(w*x,y,d*z) for x,z in cut] for y,w,d in rows], mat, loop=loop)

    outer = [(53,251,154),(72,275,171),(145,347,211),(171,355,216),
             (432,355,216),(461,344,211),(555,261,178),(637,135,121),(695,116,107)]
    decanter(outer, glass)
    decanter([(63,225,140),(97,256,157),(160,325,193),(182,332,195),
              (440,332,195),(459,324,191),(465,314,185),(461,304,180)], nectar)
    decanter([(63,231,142),(91,255,158),(163,328,196),(178,333,196)], syrup)
    decanter([(449,328,193),(457,328,193),(466,320,190),(468,312,186),
              (462,304,180),(454,303,178)], light, True)

    # Shaped metal shoe, shoulder clips and edge reeds follow the cut glass.
    decanter([(0,224,145),(9,244,160),(26,244,160),(39,235,153),
              (76,289,182),(85,287,180)], BRASS)
    decanter([(24,247,162),(31,248,163),(54,272,174),(61,273,175)], INK)
    decanter([(69,285,180),(76,294,186),(86,294,186),(92,282,178)], GOLD)
    for s in SIDES:
        for t in SIDES:
            for x,z,r,mat in [(1,.35,12,BRONZE),(.84,.76,8,GOLD)]:
                path = [(s*w*x,y,t*d*z) for y,w,d in outer[1:]]
                k.pipe(path, r, mat)
            # Long tapered reflection on the two front bevels.
            k.pipe([(s*217,179,t*199),(s*217,374,t*199),(s*217,428,t*199),
                    (s*186,488,t*189)], [1,7,8,1], light)
            for x,y,r in [(134,392,9),(158,415,6),(147,223,5)]:
                k.bead((s*x,y,t*195),r,light,.55)
        k.stone(V((s*357,300,0)), 14, 76, 43, BRASS)

    # The narrow neck reads through the air pocket above the meniscus.
    k.turn(O, [(93,611),(135,640),(148,668),(148,689),(120,704),
               (120,760),(152,774),(152,806),(138,817)], BRASS)
    k.disk(Y*730,127,45,INK,count=32)
    for y,r in [(654,144),(688,148),(763,136),(802,152)]:
        k.ring(Y*y,r,7,GOLD)
    for a in angles(16):
        v = X*cos(a)+Z*sin(a)
        k.rod(v*127+Y*711,v*127+Y*750,5,GOLD,count=6)
    k.turn(O, [(76,814),(76,838),(130,867),(130,885),(110,901)], BRONZE)
    k.ring(Y*875,128,8,GOLD)
    # Emerald crown set into the stopper.
    k.loft([[Y*y+(X*cos(a)+Z*sin(a))*r for a in angles(12,pi/12)]
            for y,r in [(881,109),(915,152),(934,152),(987,105),(1000,63)]], JADE)
    k.loft([[Y*y+(X*cos(a)+Z*sin(a))*r for a in angles(12,pi/12)]
            for y,r in [(910,149),(915,163),(931,163),(936,149)]], GOLD)

    # Double-sided hotel seal. The three stepped wing feathers turn up at
    # the shoulder of the bottle and disappear behind the sun.
    for t in SIDES:
        for i in (-1,0,1):
            x = i*43
            k.pipe([(x,651,t*116),(x,628,t*128),(x,602,t*146),
                    (x,576+24*abs(i),t*(165-16*abs(i)))],[13,16,13,2],GOLD)
        c = V((0,301,t*213))
        for s in SIDES:
            for i in range(3):
                w = 202-i*23
                y = 347-35*i
                for offset,z,mat in [(6,218,BRONZE),(0,225,GOLD)]:
                    k.plate([(s*89,y),(s*(w+offset),y+16),(s*(w-17+offset),y-11-offset),
                             (s*89,y-25-offset)],12,mat,t*z,3)
        k.disk(c,137,30,BRASS,Z,40)
        k.disk(c+t*Z*14,122,14,INK,Z,40)
        k.ring(c+t*Z*16,131,6,GOLD,Z,40)
        k.star(c+t*Z*23,115,55,12,GOLD,12)
        k.disk(c+t*Z*30,52,14,BRONZE,Z)
        k.ring(c+t*Z*37,47,6,BRASS,Z)
        k.stone(c+t*Z*36,40,40,17,light,12)


def ribbon(k, c):
    satin = finish("Kingfisher satin", "039F99", .12, .41)
    fold = finish("Folded silk", "036175", .11, .47)
    # Radial accordion folds with a rounded crest and a turned-under hem.
    def pleat(a, row, r, h):
        f = cos(28*a)
        return r+f*8, h+f*(17 if row in (1,2,3,4) else 8)
    k.turn(c, [(250,-85),(349,-92),(364,-82),(364,-58),(348,-47),(246,-43)],
           satin,Z,168,True,pleat)
    for side in SIDES:
        # Each continuous fabric strip flares, curls and splits at the end.
        # The selvedge is part of the same mesh, so it follows every fold.
        columns = [-1,-.89,-.81,-.68,-.46,-.23,0,.23,.46,.68,.81,.89,1]
        def point(u, v, back):
            drop = v*(622+u*22-94*(1-abs(u)))
            x = 76+drop*.225+u*(70+v*41)
            z = -85-27*sin(pi*v)+v*(20*cos(2*pi*u)+14*u*side)
            return c+V((side*x,-drop,z-12*back))
        rows = 12
        n = len(columns)
        rings = []
        for j in range(rows+1):
            rings.append([point(u,j/rows,0) for u in columns]+
                         [point(u,j/rows,1) for u in reversed(columns)])
        start = len(k.faces)
        k.loft(rings,satin,caps=False)
        # Close across the weave, including at the notch in the swallowtail.
        for row in (0,rows):
            base = len(k.vertices) - 2*n*(rows+1-row)
            for i in range(n-1):
                k.faces.append(tuple(base+j for j in (i,i+1,2*n-2-i,2*n-1-i)))
                k.face_finishes.append(k.materials.index(satin))
                k.smooth.append(False)
        for mat in (GOLD,fold):
            if mat not in k.materials:
                k.materials.append(mat)
        for j in range(rows):
            for i in range(2*n):
                col = min(i,2*n-2-i)
                if col in (1,10,3,8,-1,12):
                    mat = GOLD if col in (1,10) else fold
                    k.face_finishes[start+j*2*n+i] = k.materials.index(mat)


def medal(k):
    ivory = finish("Returning light", "AEFFE9", .10, .21, .78)
    c = O
    ribbon(k,c)
    k.turn(c, [(258,-55),(284,-44),(292,-25),(292,27),(283,40),(260,47)], BRASS,Z,72)
    k.ring(c-Z*24,287,8,BRONZE,Z,64)
    k.ring(c+Z*31,282,9,GOLD,Z,72)
    k.disk(c+Z*45,263,18,INK,Z,72)
    k.ring(c+Z*52,260,6,GOLD,Z,72)
    k.ring(c+Z*54,209,6,GOLD,Z,64)
    for i,a in enumerate(angles(32)):
        v = radial(a)
        p = c+v*235+Z*54
        if i%4==0:
            k.stone(p,14,17,9,GOLD)
        else:
            k.rod(p-5*v,p+5*v,3,BRASS,count=6)
    # Coin relief beneath the arrow. Raised ridges split each ray into
    # a lit and a shaded plane.
    k.disk(c+Z*54,204,19,BRONZE,Z,64)
    for i,a in enumerate(angles(24)):
        v = radial(a)
        k.add([c+Z*59,c+radial(a-pi/24)*201+Z*62,c+v*201+Z*77,
               c+radial(a+pi/24)*201+Z*62,c+v*185+Z*47],
              [(0,1,2),(0,2,3),(0,3,4),(0,4,1),(1,4,2),(2,4,3)],
              GOLD if i%2==0 else BRASS)
    k.disk(c+Z*74,153,24,BRASS,Z,56)
    k.disk(c+Z*86,145,16,INK,Z,56)
    k.ring(c+Z*95,143,5,GOLD,Z,56)
    # A single broad returning arrow with a swept head and tapered tail.
    end = radians(114)
    sweep = [radians(-171)+(end-radians(-171))*i/48 for i in range(49)]
    edge = [radial(a)*(100+s*(6+10*i/48)) for s in SIDES
            for i,a in (list(enumerate(sweep)) if s<0 else reversed(list(enumerate(sweep))))]
    head = [radial(end)*66,radial(end)*94+radial(end+pi/2)*57,radial(end)*132]
    shape = edge[:49]+head+edge[49:]
    k.plate([(p.x,p.y) for p in shape],18,ivory,101,4)
    k.star(c+Z*99,54,32,12,GOLD,13)
    k.oval(c+Z*103,(28,28,15),BRASS,24,10)
    # Gilt clasp on the reverse.
    k.disk(c-Z*54,227,14,BRONZE,Z,48)
    k.ring(c-Z*62,205,7,GOLD,Z,48)
    for s in SIDES:
        k.box((s*144,0,-79),(44,55,49),BRASS,7)
    k.rod((-161,0,-98),(169,0,-98),10,GOLD,count=12)


def export(name, build):
    k = Jewel()
    build(k)
    low, high = [V(list(map(f,zip(*k.vertices)))) for f in (min,max)]
    center = (low+high)*.5
    k.vertices = [(V(p)-center)/(high.y-low.y) for p in k.vertices]
    bpy.ops.object.select_all(action='DESELECT')
    obj = k.build(name)
    bpy.context.view_layer.objects.active = obj
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm,faces=list(bm.faces),ngon_method='EAR_CLIP')
    assert all(e.is_manifold for e in bm.edges)
    assert all(f.calc_area()>1e-13 for f in bm.faces)
    for e in bm.edges:
        if e.calc_face_angle()>radians(46):
            e.smooth = False
    count = len(bm.faces)
    assert count < 25000, count
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=radians(60),island_margin=.001,scale_to_bounds=True)
    bpy.ops.object.mode_set(mode='OBJECT')
    path = ROOT / "assets/props/fight" / (name+".glb")
    path.parent.mkdir(parents=True,exist_ok=True)
    status = bpy.ops.export_scene.gltf(
        filepath=str(path),export_format="GLB",export_yup=True,use_selection=True,
        export_materials="EXPORT",export_normals=True,export_texcoords=True,
        export_tangents=False,export_vertex_color="NONE",export_animations=False,
        export_cameras=False,export_lights=False)
    assert status == {'FINISHED'}
    print(name, count, "triangles", path.stat().st_size, "bytes", flush=True)
    return obj


def studio():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = 640
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    world = scene.world
    nodes, links = world.node_tree.nodes, world.node_tree.links
    mix = nodes.new("ShaderNodeMixRGB")
    mix.inputs[1].default_value = (.34,.4,.48,1)
    mix.inputs[2].default_value = (.007,.036,.045,1)
    links.new(nodes.new("ShaderNodeLightPath").outputs['Is Camera Ray'],mix.inputs[0])
    links.new(mix.outputs[0],nodes['Background'].inputs[0])
    nodes['Background'].inputs[1].default_value = 1

    def aim(obj,pos):
        obj.location = pos
        obj.rotation_euler = (-V(pos)).to_track_quat('-Z','Y').to_euler()

    for pos,power,size,tint in [
            ((-1.7,-2,2.2),140,1.6,(1,.84,.65)),
            ((2,-1,.5),66,1.2,(.65,.86,1)),
            ((.3,1.4,1.2),160,1.1,(1,.94,.78))]:
        bpy.ops.object.light_add(type='AREA')
        light = bpy.context.object
        aim(light,pos)
        light.data.energy = power
        light.data.color = tint
        light.data.shape = 'DISK'
        light.data.size = size
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    aim(cam,(1.55,-4,.77))
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 1.20


if __name__ == '__main__':
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
    render = '--render' in sys.argv
    if render:
        studio()
    for name, build in [('sun_tonic',tonic),('second_try',medal)]:
        obj = export(name,build)
        if render:
            out = ROOT / "evidence/fight-offers" / (name+".png")
            out.parent.mkdir(parents=True,exist_ok=True)
            bpy.context.scene.render.filepath = str(out)
            bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(obj,do_unlink=True)
