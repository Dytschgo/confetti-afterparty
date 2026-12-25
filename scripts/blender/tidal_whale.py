"""Blender 5.3 --background --factory-startup --python-exit-code 1 --python scripts/blender/tidal_whale.py

One metre-scale, vertex-painted mesh. Author in engine axes (+X nose,
+Y dorsal, Z span), converting once at insertion. No baked swimming pose.
"""
from math import cos, sin, pi, tau, exp, sqrt, floor
from pathlib import Path
import struct
import json

import bpy
import bmesh


HERE = Path(__file__).resolve().parent
IN_PROJECT = HERE.parts[-2:] == ("scripts","blender")
OUT = (HERE.parents[1] / "assets/scale" if IN_PROJECT else HERE) / "tidal-whale.glb"
vertices, paint, faces = [], [], []


def color(hex_code):
    def linear(i):
        v = int(hex_code[i:i+2], 16) / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055)**2.4
    return tuple(linear(i) for i in (0, 2, 4))


BACK, SIDE, SILVER, CREAM, BLUE, INK, GOLD = map(
    color, ("254664", "417990", "a4d4d9", "f0ecda", "688f9f", "101d35", "e4a552"))


def mix(a, b, t):
    t = max(0., min(1., t))
    return tuple(x+(y-x)*t for x,y in zip(a,b))


def ramp(lo, hi, value):
    u = max(0., min(1., (value-lo)/(hi-lo)))
    return u*u*(3-2*u)


def salt(x,y,z):
    # Object-space value noise baked once in Blender. Sampling the actual
    # position avoids a colour seam between the two sides of the back.
    ix,iy,iz = floor(x),floor(y),floor(z)
    a,b,c = (ramp(0,1,t-floor(t)) for t in (x,y,z))
    def row(j,k):
        n = ix*173 + j*337 + k*919
        def lattice(i):
            r = (i ^ (i >> 13)) * 1597334677
            return ((r ^ (r >> 16)) & 65535)/65535
        return (1-a)*lattice(n)+a*lattice(n+173)
    def sheet(k):
        return (1-b)*row(iy,k)+b*row(iy+1,k)
    return (1-c)*sheet(iz)+c*sheet(iz+1)


def patina(c,x,y,z):
    # Slate islands with finer chalk freckles. Keep the ventral pleats
    # pale and recognisable at the long sightline across the tunnel.
    ink = salt(1.57*x,3.7*y,3.7*z)
    fleck = salt(7.4*x,12.1*y,12.1*z)
    c = mix(c,INK,0.23*ramp(.55,.76,ink+.26*(fleck-.5)))
    c = mix(c,SILVER,0.13*ramp(.52,.76,1-ink))
    return mix(c,CREAM,.32*ramp(.77,.94,fleck)*ramp(.42,.7,ink))


def vertex(p, c):
    x,y,z = p
    vertices.append((x,-z,y))
    paint.append((*c,1.))
    return len(vertices)-1


def loft(count, sides, sample):
    """Closed sections with concentric caps inside the adjoining surface."""
    prev = None
    for i in range(count+1):
        row = [vertex(*sample(i/count,j*tau/sides)) for j in range(sides)]
        if prev is None:
            faces.append(tuple(reversed(row)))
        else:
            for j in range(sides):
                faces.append((prev[j-1],prev[j],row[j],row[j-1]))
        prev = row
    faces.append(tuple(prev))


def oval(p, radii, dye, sides=10):
    def sample(u,a):
        b = (u-.5)*(pi-.09)
        return (p[0]+radii[0]*cos(b)*cos(a),p[1]+radii[1]*sin(b),
                p[2]+radii[2]*cos(b)*sin(a)),dye
    loft(6,sides,sample)


# (X, centre height, dorsal rise, belly drop, half beam).
# Raised caudal keel, narrow tail stock, small swept dorsal shoulder,
# massive ventral pouch, then the low, broad and gently arched rostrum.
STATIONS = [
    (-4.48,-.085,.048,.048,.085),(-4.20,-.05,.137,.135,.20),
    (-3.78,-.03,.212,.208,.143),(-3.30,.0,.305,.246,.192),
    (-2.62,.02,.443,.345,.292),(-2.10,.035,.598,.42,.394),
    (-1.72,.04,.631,.492,.478),(-.90,.04,.725,.59,.624),
    (0,.045,.842,.702,.787),(.94,.038,.916,.863,.92),
    (1.82,.026,.946,.978,.995),(2.52,.012,.874,.962,.976),
    (3.08,.015,.745,.844,.883),(3.51,.044,.60,.698,.797),
    (4.01,.098,.424,.578,.672),(4.52,.154,.268,.439,.516),
    (4.88,.177,.176,.289,.343),(5.05,.169,.117,.178,.195),
    (5.105,.162,.047,.079,.073)]


def section(x):
    i = next((k for k in range(len(STATIONS)-1) if x <= STATIONS[k+1][0]), len(STATIONS)-2)
    l,a,b,r = (STATIONS[max(0,min(len(STATIONS)-1,k))] for k in (i-1,i,i+1,i+2))
    span = b[0]-a[0]
    u = (x-a[0])/span
    return tuple(a[k]+(b[k]-a[k])*u*u*(3-2*u)+span*u*(1-u)*(
        (1-u)*(b[k]-l[k])/(b[0]-l[0])-u*(r[k]-a[k])/(r[0]-a[0])) for k in range(1,5))


def skin(x,a):
    mid,upper,lower,w = section(x)
    # a=0 at dorsal midline. The paired pleats fan out beneath the jaw.
    v,s = cos(a),sin(a)
    throat = ramp(.18,1.75,x)*ramp(5.11,4.79,x)*ramp(.03,-.27,v)
    groove = (.5+.5*cos(30*(a-pi)))**3*throat
    y = mid+v*((upper if v>0 else lower)-.039*groove)
    z = s*(w-.032*groove)
    edge = -.41+.072*sin(x*2.37)+.044*sin(x*7.41+s*4)+.17*ramp(2,4,x)
    c = mix(BACK,SIDE,ramp(.93,-.14,v))
    c = patina(c,x,y,z)
    # Set back the orbit into a shadowed, tapered groove.
    well = ((x-2.9)/.265)**2 + ((y+.019)/.136)**2
    c = mix(c,INK,.67*exp(-well))
    c = mix(c,BACK,.35*exp(-((x-1.72)/.52)**2-((y+.2)/.18)**2))
    c = mix(c,mix(SILVER,CREAM,ramp(-.27,-.84,v)),ramp(edge+.10,edge-.06,v))
    c = mix(c,BLUE,.66*groove)
    return (x,y,z),c


def body():
    # Denser loops towards the pleated jaw. The tail has enough rings for
    # continuous shader bending rather than a rigid hinge at the flukes.
    loft(80,96,lambda t,a: skin(-4.48+9.585*(1.46*t-.46*t*t),a))
    def dorsal(t,a):
        x = -1.92-.51*t-.17*t*t
        radius = .014+.50*(1-t)**2.15
        return (x+radius*cos(a),.513+.52*t,.096*(1-.91*t)*sin(a)),mix(BACK,SIDE,t*.65)
    loft(12,12,dorsal)
    for side in (-1,1):
        # Lip folds curve up the flanks to just below and ahead of the eyes.
        def lip(t,a,lower=False):
            x = 2.85+2.249*t
            fullness = sin(pi*t)**.6
            angle = 1.82-.42*t+.08*sin(t*tau)
            _,y,z = skin(x,side*angle)[0]
            if lower:
                r = .005+.024*fullness
                return (x,y-.042*fullness+r*cos(a),z+side*(.013*fullness+r*sin(a))),mix(BLUE,SILVER,.5+.46*cos(a))
            r = .007+.014*fullness
            return (x,y+r*cos(a),z+side*(.021*fullness+r*sin(a))),INK
        loft(28,8,lip)
        loft(28,8,lambda t,a: lip(t,a,True))
        x,y,z = skin(2.90,side*1.61)[0]
        oval((x,y,z),(.162,.096,.051),INK)
        oval((x+.005,y,z+.038*side),(.089,.058,.042),GOLD,14)
        oval((x+.009,y+.005,z+.060*side),(.067,.046,.032),INK,14)
        oval((x+.029,y+.021,z+.087*side),(.014,.012,.007),CREAM,8)
        for lid in (-1,1):
            def eyelid(t,a):
                u = 2*t-1
                span = sin(pi*t)**.7
                r = .005+(.026 if lid==1 else .015)*span
                dx = .165*u
                return (x+dx,y+.016*u+lid*(.007+.067*span)+r*cos(a),
                        z+side*(.008+.042*span-.19*dx+r*sin(a))),mix(BACK,SIDE,.44+.42*cos(a))
            loft(16,8,eyelid)
        # Paired blowholes and the two irregular rows of sensory tubercles.
        x,y,z = skin(3.02,side*.12)[0]
        oval((x,y,z),(.133,.016,.042),INK)
        for j in range(7):
            x = 3.47+.236*j
            _,y,z = skin(x,side*(1.04-.20*sin(j*.53)))[0]
            size = .057+.012*cos(j*3.1)
            oval((x,y,z),(size*1.3,size,size),mix(SIDE,BLUE,j/8),8)
    for j in range(5):
        x,y,z = skin(3.56+.282*j,0)[0]
        oval((x,y,z),(.072,.052,.054),SIDE,8)


def fins(side):
    def flipper(t,a):
        # Broad shoulder, knuckled leading edge and an upturned, rolled tip.
        reach = .72+2.17*t
        chord = (.33+.18*sin(pi*t)-.225*t)*(.12+.88*ramp(1.,.81,t)**.48)
        front = max(0.,cos(a))
        dx = chord*cos(a)+.052*front**3*sin(18*pi*t)*sin(pi*t)
        dy = (.136-.122*t)*sin(a)
        roll = .12+.52*t+.05*side
        x = 1.94-1.76*t-.78*t*t+dx*cos(roll)-dy*sin(roll)
        y = -.16-.94*t+.41*t**5+dx*sin(roll)+dy*cos(roll)
        z = side*(reach+.46*dx)
        # Ivory flight panels break into slate islands on the upper face.
        patch = salt(x*2.9,y*3.7,z*3.7)
        c = mix(SIDE,CREAM,ramp(.12,.49,t+.16*(patch-.5)))
        c = mix(c,BACK,.92*ramp(.54,.95,t+.36*(patch-.5))*ramp(-.53,.25,sin(a)))
        c = mix(c,BLUE,.82*ramp(.68,1.,front)*(.5+.5*cos(18*pi*t)))
        c = mix(c,INK,.44*ramp(.68,.94,-cos(a)))
        c = patina(c,x,y,z)
        return (x,y,z),c
    loft(38,16,flipper)

    def fluke(t,a):
        # A deep central notch sweeps into two broad lobes with scalloped
        # trailing margins. Both roots intersect the caudal stock.
        leading = -3.84-.46*t-.89*t*t
        trailing = -4.49-.43*ramp(0,.235,t)-.269*t**3
        trailing += .035*sin(t*15*pi)*sin(pi*t)
        chord = max(.018,leading-trailing)
        x = (leading+trailing)*.5+.5*chord*cos(a)
        y = -.064+.075*sin(t*pi)-.12*t**3+.075*chord*sin(a)+.035*cos(a)
        z = side*(.008+1.71*t)
        border = .5+.5*sin(29*t+3.3*cos(a)+side)
        c = mix(SIDE,BACK,.5+.48*cos(4*t))
        c = mix(c,CREAM,ramp(-.14,-.72,sin(a))*ramp(.10,.26,t)*ramp(1.,.78,t))
        c = mix(c,SILVER,ramp(-.71,-.98,cos(a))*(.45+.46*border))
        return (x,y,z),patina(c,x,y,z)
    loft(36,14,fluke)


def markings():
    # Flattened old rake marks follow the shoulder instead of raised dots.
    for side in (-1,1):
        for i in range(3):
            def rake(t,a):
                x = (-1.30 if side>0 else .64)+.063*i+.29*t
                angle = 1.31+.09*side-.4*t+.043*sin(pi*t)+.034*i
                _,y,z = skin(x,side*angle)[0]
                r = .002+.011*sin(pi*t)
                return (x,y+r*cos(a),z+side*r*sin(a)),mix(BLUE,SILVER,.6*sin(pi*t))
            loft(9,6,rake)


def export():
    mesh = bpy.data.meshes.new("Humpback")
    mesh.from_pydata(vertices,[],faces)
    assert not mesh.validate()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    assert all(edge.is_manifold for edge in bm.edges)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    for face in mesh.polygons:
        face.use_smooth = True
    colors = mesh.color_attributes.new(name="COLOR_0",type="FLOAT_COLOR",domain="POINT")
    for i,dye in enumerate(paint):
        colors.data[i].color = dye
    obj = bpy.data.objects.new("Humpback",mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(OUT),export_format='GLB',export_yup=True,
        export_vertex_color='ACTIVE',export_texcoords=False,export_animations=False,
        export_cameras=False,export_lights=False)
    data = OUT.read_bytes()
    size = struct.unpack_from("<I",data,12)[0]
    gltf = json.loads(data[20:20+size])
    assert len(gltf['meshes'])==1 and len(gltf['meshes'][0]['primitives'])==1
    part = gltf['meshes'][0]['primitives'][0]
    pos = gltf['accessors'][part['attributes']['POSITION']]
    col = gltf['accessors'][part['attributes']['COLOR_0']]
    assert pos['count']==col['count'] and 'NORMAL' in part['attributes']
    print("HUMPBACK",pos,col,gltf['accessors'][part['indices']]['count']//3,"triangles",len(data),"bytes")
    if not IN_PROJECT:
        baseline = HERE.parents[3] / 'assets/scale/tidal-whale.glb'
        raw = baseline.read_bytes()
        old = json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])
        prim = old['meshes'][0]['primitives'][0]
        ref = old['accessors'][prim['attributes']['POSITION']]
        print("BASELINE",ref,old['accessors'][prim['indices']]['count']//3,"triangles",len(raw),"bytes")
        assert all(abs(a-b)<1.e-5 for k in ('min','max') for a,b in zip(ref[k],pos[k]))
        assert gltf['accessors'][part['indices']]['count'] <= old['accessors'][prim['indices']]['count']
        # Same envelope check as verify/focused/reef_checks.gd. Conservative
        # for both sides and all phases of the pectoral and tail strokes.
        beam = 0.
        for x,nz,y in vertices:
            u = min(1.,max(0.,(.65-x)/5.7))
            reach = ramp(.85,2.85,abs(nz))*ramp(-1.8,.75,x)
            beam = max(beam,sqrt((abs(y)+1.14*u*u+.48*reach)**2+(abs(nz)+.13*u)**2))
        margin = min(20.6-sqrt(13**2+11**2),18.2-sqrt(9.2**2+8.8**2))-beam
        print("MAX STROKE BEAM",beam,"MINIMUM GLAZING MARGIN",margin)
        assert margin > 0.


bpy.ops.wm.read_factory_settings(use_empty=True)
body()
fins(-1)
fins(1)
markings()
export()
