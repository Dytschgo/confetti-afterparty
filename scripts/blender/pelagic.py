"""Generate the silver runner, a motion-ready offshore jack. Blender 5.3.
blender -b -t 2 -noaudio --factory-startup --python-exit-code 1 -P scripts/blender/pelagic.py
"""
import bpy
import bmesh
import struct
import json
from pathlib import Path
from math import sin, cos, tau

here = Path(__file__).resolve().parent
dest = here if here.name == "pelagic" else here.parents[1] / "assets/scale"
out = dest / "pelagic.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
points, dye, polys = [], [], []

def add(p, hexcol):
    x,y,z = p
    points.append((x, -z, y))
    dye.append(tuple(((int(hexcol[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))+(1.,))
    return len(points)-1

def bridge(a,b):
    for i in range(len(a)):
        polys.append((a[i-1],a[i],b[i],b[i-1]))

# Sections follow the spine from caudal peduncle to lips. Half heights,
# half thickness and lateral line elevation measured in metres.
sections = [
    (-.355,.009,.006,.000),(-.304,.020,.013,.000),(-.258,.024,.016,-.001),
    (-.208,.038,.025,.003),(-.128,.069,.041,.010),(-.030,.103,.057,.021),
    (.081,.126,.067,.029),(.174,.133,.072,.036),(.254,.123,.069,.037),
    (.318,.103,.060,.035),(.376,.079,.045,.026),(.434,.044,.028,.005),
    (.462,.020,.015,-.006),(.468,.007,.006,-.008)]
profile = [(1,0,"123357"),(.86,.52,"155577"),(.61,.80,"21778e"),
           (.21,1,"7ec2bd"),(.12,1,"ebcf71"),(.015,1,"d5eae5"),
           (-.54,.84,"96c6d2"),(-.9,.44,"eef4ed"),(-1,0,"d8eced")]
row = profile + [(h,-w,c) for h,w,c in profile[-2:0:-1]]
last = None
for x,h,w,mid in sections:
    ring = [add((x,y*h+mid*(1-abs(y)),w*z),c) for y,z,c in row]
    if last is None:
        polys.append(tuple(ring))
    else:
        bridge(last,ring)
    last = ring
polys.append(tuple(last))

def fin(stations, colors):
    # Crown a slim, closed fin membrane between two curved marginal rays.
    last = None
    for a,b,v in stations:
        m = [(i+j)/2 for i,j in zip(a,b)]
        ring = [add(a,colors[0]),add([i+j for i,j in zip(m,v)],colors[1]),
                add(b,colors[2]),add([i-j for i,j in zip(m,v)],colors[1])]
        if last is None:
            polys.append(tuple(ring))
        else:
            bridge(last,ring)
        last=ring
    polys.append(tuple(last))

for s in [-1,1]:
    fin([((x,y*s,z),(u,v*s,z),(0,0,d)) for x,y,u,v,z,d in [
        (-.304,-.003,-.399,-.003,0,.010),(-.347,.056,-.428,.053,.003,.007),
        (-.406,.107,-.467,.108,.006,.005),(-.499,.162,-.509,.159,.014,.002)]],
        ("116174","f7bd42","c27a2d"))
    for x,y,u,v,tip,height in [(.208,.103,.099,.115,.093,.182),
                                (.092,.109,-.20,.034,-.034,.195),
                                (.010,-.078,-.211,-.032,-.087,-.145)]:
        if s==1:
            fin([((x,y,0),(u,v,0),(0,0,.009)),
                 (((x+tip)*.5,(y+height)*.5,0),((tip*3+u)*.25,(v+height)*.5,0),(0,0,.006)),
                 ((tip,height,.003),(tip-.012,height*.96,.003),(0,0,.002))],
                 ("135473","3998a0","b9e6ce"))
    fin([((.239,.012,.063*s),(.228,-.031,.061*s),(0,.003,.005)),
         ((.150,.020,.115*s),(.159,-.009,.106*s),(0,.003,.003)),
         ((.048,.067,.144*s),(.051,.058,.143*s),(0,.001,.001))],
        ("123353","297c95","63a69e"))
    fin([((.192,-.085,.031*s),(.140,-.084,.031*s),(0,0,.006)),
         ((.096,-.135,.049*s),(.089,-.13,.048*s),(0,0,.002))],
        ("b38745","e6c457","a4ceca"))
    # Dark limbal ring, brass iris, black pupil and a glint, slightly
    # pitched around the tapered head. A curved gill edge and short jaw line.
    previous = None
    for r,z,col in [(.031,.056,"14263e"),(.025,.062,"efc26c"),
                    (.018,.066,"091828"),(.015,.068,"091828")]:
        ring=[]
        for i in range(10):
            theta=tau*i/10
            dx,dy=r*cos(theta),r*sin(theta)
            ring.append(add((.346+dx,.030+dy,(z-dx*.24)*s),col))
        if previous:
            bridge(previous,ring)
        previous=ring
    center=add((.35,.033,.069*s),"071527")
    for i in range(10):
        polys.append((previous[i-1],previous[i],center))
    polys.append(tuple(add((.351+dx,.039+dy,.070*s),"effff7")
                       for dx,dy in [(-.005,0),(0,.005),(.006,0),(0,-.005)]))
    for path in [[(.285,.081,.051),(.257,.034,.071),(.266,-.016,.070),(.288,-.063,.050)],
                 [(.392,-.023,.043),(.43,-.019,.031),(.466,-.009,.014)]]:
        last=None
        for x,y,z in path:
            pair=[add((x+off,y+off,z*s),"1a4e61") for off in (-.003,.003)]
            if last:
                polys.append((last[0],last[1],pair[1],pair[0]))
            last=pair

mesh=bpy.data.meshes.new("SilverRunner")
mesh.from_pydata(points,[],polys)
assert not mesh.validate()
bm=bmesh.new()
bm.from_mesh(mesh)
assert all(f.calc_area()>1e-10 for f in bm.faces)
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
bm.to_mesh(mesh)
bm.free()
mesh.update()
for face in mesh.polygons:
    face.use_smooth=True
colors=mesh.color_attributes.new(name="COLOR_0",type="FLOAT_COLOR",domain="POINT")
for i,c in enumerate(dye):
    colors.data[i].color=c
obj=bpy.data.objects.new("SilverRunner",mesh)
bpy.context.collection.objects.link(obj)
bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',export_yup=True,
                         export_vertex_color='ACTIVE',export_texcoords=False,
                         export_animations=False,export_cameras=False,export_lights=False)
data=out.read_bytes()
doc=json.loads(data[20:20+struct.unpack_from("<I",data,12)[0]])
part,=doc['meshes'][0]['primitives']
size=doc['accessors'][part['attributes']['POSITION']]
tris=doc['accessors'][part['indices']]['count']//3
assert len(doc['meshes'])==1 and tris<=800 and size["count"]==doc["accessors"][part["attributes"]["COLOR_0"]]["count"]
print("RUNNER",size,tris,len(data))
