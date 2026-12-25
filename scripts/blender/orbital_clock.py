"""Orbital Pavilion astrolabe. Run blender -b --factory-startup --python-exit-code 1 --python scripts/blender/orbital_clock.py.

Clock centre (0,5.65,-9.75), forward +Z. The three coaxial carriers
travel in disjoint annuli, so any relative phase is safe.
"""
import sys
from math import cos, sin, tau, pi, hypot
from pathlib import Path
import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import box, cylinder, lathe, material, mesh, merge, point, tube_ring

ROOT = Path(__file__).resolve().parents[2]
F = (0,0,1)


def polar(r,a,z):
    return (r*cos(a),r*sin(a),z)


def kite(a, r0, r1, half, z, finish):
    """Faceted, ridged pointer with a planar back."""
    pivot = r0*.65+r1*.35
    x,y,_ = polar(pivot,a,z)
    u,v = -sin(a)*half,cos(a)*half
    vs = [polar(r1,a,z),(x+u,y+v,z),polar(r0,a,z),(x-u,y-v,z),(x,y,z+.035)]
    return mesh("Ray",vs,[(0,3,2,1)]+[(j,(j+1)%4,4) for j in range(4)],finish)


def globe(center,r,finish,n=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=n,ring_count=n//2,radius=r,location=point(center))
    obj = bpy.context.object
    for face in obj.data.polygons:
        face.use_smooth = True
    obj.data.materials.append(finish)
    return obj


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ink = material("Prussian enamel","132347",.34,.30,.15)
    cobalt = material("Lapis lacquer","226383",.27,.26,.20)
    brass = material("Sunburst brass","F7B852",.66,.25,.32)
    pearl = material("Frosted opal","FFF2C3",.03,.36,1.2)
    ice = material("Glacier","4FEAFF",.12,.28,1.18)
    ember = material("Vermilion","FF7036",.23,.28,.7)

    # The rail at y=7.88 projects .296 from the z=-11 facade.
    frame = [cylinder("Dial",(0,0,-.157),F,1.46,.120,ink,72,False)]
    for side in (-1,1):
        x = side*.46
        frame.append(box("Heel",(x,2.19,-.912),(.40,.26,.14),ink,.032))
        frame.append(box("Cantilever",(x,2.19,-.53),(.18,.14,.70),brass,.025))
        frame.append(box("Collar",(x,2.19,-.166),(.26,.22,.22),cobalt,.026))
        frame.append(cylinder("Rosette",(x,2.19,-.043),F,.082,.038,brass,12,False))
        frame.append(cylinder("Pearl stud",(x,2.19,-.018),F,.041,.023,pearl,12,False))
        frame.append(cylinder("Suspension",(x,1.827,-.166),(0,1,0),.065,.57,brass,12,False))
        for y in (1.61,2.06):
            frame.append(cylinder("Ferrule",(x,y,-.166),(0,1,0),.097,.084,ink,12,False))
    frame.append(lathe("Housing",(0,0,0),F,
        [(1.39,-.23),(1.59,-.23),(1.64,-.18),(1.64,.018),(1.596,.075),(1.402,.075),(1.38,.043),(1.38,-.18)],cobalt,80))
    for r,z,w,finish in [(1.611,.064,.032,brass),(1.576,.083,.014,pearl),
                         (1.41,.08,.027,brass),(1.373,.019,.018,ice)]:
        frame.append(tube_ring("Bezel",(0,0,z),F,r,w,finish,80,5))
    for i in range(60):
        a = tau*i/60
        if i%5:
            frame.append(box("Minute",polar(1.514,a,.084),(.018,.072,.027),brass,0,polar(1,a,0)))
        else:
            frame.append(kite(a,1.424,1.572,.048,.091,pearl if i%15 else ember))
    for i in range(32):
        a = tau*(i+.45)/32
        r = [.562,.92,1.005,1.285][i%4]
        frame.append(kite(a,r-.035,r+.048,.023,-.091,ice if i%3 else pearl))
    for r in (.73,1.166):
        frame.append(lathe("Runner",(0,0,0),F,[(r-.034,-.108),(r+.034,-.108),(r+.034,.004),(r-.034,.004)],cobalt,64))

    sun = [cylinder("Axle",(0,0,-.036),F,.244,.15,brass,32,False),
           globe((0,0,.122),.258,pearl,24),
           tube_ring("Corona",(0,0,.113),F,.272,.035,brass,48)]
    for i in range(24):
        a = i*tau/24
        sun.append(kite(a,.283,.505 if i%2==0 else .405,.037,.1,brass if i%2 else ember))
    inner = [tube_ring("First orbit",(0,0,.022),F,.73,.027,brass,60)]
    outer = [tube_ring("Second orbit",(0,0,.022),F,1.166,.027,brass,72)]
    # Satellites have dedicated bearings. The broad rings of the gas giant
    # lie mostly tangent to its orbital path.
    for carrier,r,a,size,m in [(inner,.73,2.35,.163,ice),(inner,.73,5.49,.079,pearl),
                               (outer,1.166,.33,.137,ember),(outer,1.166,3.71,.105,ice)]:
        height = .255 if m == ember else .088+size*.72
        neck = height-size*.72
        carrier.append(cylinder("Bearing",polar(r,a,(neck+.02)/2),F,size*.69,neck,brass,16,False))
        center = polar(r,a,height)
        carrier.append(globe(center,size,m,20))
        if m == ember:
            axis = (cos(a),sin(a),.70)
            # Clearance from the fixed runner and the moving carrier below.
            assert height-.234/(1+.70**2)**.5-.009 > .049
            for radius,w,t in [(.201,.016,brass),(.234,.009,pearl)]:
                carrier.append(tube_ring("Saturn",center,axis,radius,w,t,32,5))
        elif m == ice:
            carrier.append(tube_ring("Equator",center,(.34,.93,.24),size,.012,cobalt,28,5))

    total = 0
    for name,parts,lo,hi in [('OrreryFrame',frame,0,3),('Sun',sun,0,.51),
                             ('InnerOrbit',inner,.54,.93),('OuterOrbit',outer,.96,1.344)]:
        obj = merge(name,parts)
        bpy.context.view_layer.update()
        assert not obj.data.validate()
        obj.data.calc_loop_triangles()
        assert all(t.area>1e-10 for t in obj.data.loop_triangles)
        pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
        rs = [hypot(v.x,v.z) for v in pts]
        print("LAYER",name,len(obj.data.loop_triangles),len(obj.data.materials),min(rs),max(rs),min(-v.y for v in pts),max(-v.y for v in pts))
        assert min(rs)>=lo and max(rs)<=hi
        assert all(abs(v.x)<1.65 and -1.65<=v.z<=2.33 and -.47<=v.y<=1 for v in pts)
        total += len(obj.data.loop_triangles)
    print("TOTAL",total)
    bpy.ops.export_scene.gltf(filepath=str(ROOT/"assets/props/orbital-clock.glb"),
        export_format="GLB",export_texcoords=False,export_animations=False,export_cameras=False,export_lights=False)


if __name__ == "__main__":
    build()
