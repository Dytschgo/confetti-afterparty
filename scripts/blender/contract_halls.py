"""Build the six contract halls. Blender 5.3 --background --factory-startup
--python-exit-code 1 --python scripts/blender/contract_halls.py [-- --previews]

Add -- --sunrise-only, --winter-only, --ocean-only, --arena-only, --orbit-only or --aurora-only to rebuild one hall.

Y-up metres. Panel coordinates use +Z inward. Everything outside the play rectangle
is static scenery, batched by finish so the far skyline costs no per-building draws.
"""
from collections import defaultdict
from math import cos, sin, pi, tau, radians, sqrt
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector as V

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import material, point

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/scale"
PREVIEW = ROOT / "evidence/scale-venues"
# slug, floor, iron, panel, gilding, porcelain, key, accent, horizon, zenith, distance
PALETTES = [
    ("sunrise", "dfb98b", "402740", "754357", "e9a75c", "fff3bf", "ffdb84", "ff8473", "ffb16b", "926aaf", "a55469"),
    ("winter", "b9d1c9", "123746", "1b635d", "d9b46e", "e3fff9", "92ffe2", "fff7b4", "d6f7fe", "6c9ec0", "548197"),
    ("ocean", "809fa7", "143042", "16577a", "f49256", "e0eeeb", "90eeff", "ffa457", "ffdab3", "5193c6", "376482"),
    ("neon", "252943", "171932", "442965", "ad6ab5", "f7e4ff", "fc428f", "31dbff", "77336d", "271d50", "382356"),
    ("orbit", "98a7be", "182336", "405473", "939faf", "deeafc", "abecff", "ff854a", "2e356b", "080b21", "242b50"),
    ("aurora", "443d72", "162846", "4e4681", "f5bd69", "ffeee7", "54ffe8", "ff85bb", "554383", "0f1535", "292553"),
]
X, Y, Z = V((1,0,0)), V((0,1,0)), V((0,0,1))
O = V((0,0,0))


def basis(yaw=0, center=O):
    global U, W, origin
    U, W = X*cos(yaw)-Z*sin(yaw), Z*cos(yaw)+X*sin(yaw)
    origin = V(center)


def add(mat, vertices, faces):
    verts, polys = batches[mat]
    base = len(verts)
    for x,y,z in vertices:
        verts.append(point(origin + x*U + y*Y + z*W))
    for f in faces:
        polys.append(tuple(base+j for j in f))


def quad(mat, a,b,c,d):
    add(mat, (a,b,c,d), [(0,1,2,3)])


def slab(m, c, size, bevel=0):
    # A machined rectangular plate with clipped corners and front edge chamfer.
    x,y,z = c
    a,b,h = (s*0.5 for s in size)
    r = min(bevel,a*.75,b*.75,h*.90)
    if r:
        def contour(d):
            s,t,k = a-d,b-d,r-d*.5
            return [(-s+k,-t),(s-k,-t),(s,-t+k),(s,t-k),(s-k,t),(-s+k,t),(-s,t-k),(-s,-t+k)]
        loops = [(contour(0), -h),(contour(0), h-r*.42),(contour(r*.42),h)]
    else:
        loop = [(-a,-b),(a,-b),(a,b),(-a,b)]
        loops = [(loop,-h),(loop,h)]
    n = len(loops[0][0])
    vs = [(x+i,y+j,z+k) for loop,k in loops for i,j in loop]
    fs = [tuple(reversed(range(n))), tuple(range(len(vs)-n,len(vs)))]
    for off in range(0,len(vs)-n,n):
        for j in range(n):
            p = off+j
            q = off+(j+1)%n
            fs.append((p,q,q+n,p+n))
    add(m,vs,fs)


def spar(m, a, b, radius, sides=8, end=None):
    p,q = V(a),V(b)
    axis = (q-p).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    vs = [center+r*(u*cos(tau*i/sides)+v*sin(tau*i/sides))
          for center,r in ((p,radius),(q,radius if end is None else end)) for i in range(sides)]
    fs = [tuple(reversed(range(sides))),tuple(range(sides,2*sides))]
    for i in range(sides):
        j = (i+1)%sides
        fs.append((i,j,j+sides,i+sides))
    add(m,vs,fs)


def arc(m, center, radius, tube, start=0, stop=tau, horizontal=False, count=36, slope=0):
    # A rolled channel with a hexagonal section.
    vs,fs = [],[]
    up = X*sin(slope)+Y*cos(slope)
    right = X*cos(slope)-Y*sin(slope)
    for n in range(count+1):
        t = start+(stop-start)*n/count
        radial = (X*cos(t)+Z*sin(t)) if horizontal else (right*cos(t)+up*sin(t))
        normal = Y if horizontal else -Z
        for j in range(6):
            angle = tau*j/6
            vs.append(V(center)+radial*(radius+tube*cos(angle))+normal*tube*sin(angle))
            if n:
                a,b = (n-1)*6+j,(n-1)*6+(j+1)%6
                fs.append((a,b,b+6,a+6))
    add(m,vs,fs)


def gem(m,c,r,aspect=1.0,n=8):
    vs = [V(c)+Y*r*aspect,V(c)-Y*r*aspect]
    vs.extend(V(c)+r*(X*cos(i*tau/n)+Z*sin(i*tau/n)) for i in range(n))
    fs = []
    for i in range(n):
        a,b = i+2,(i+1)%n+2
        fs.extend([(0,b,a),(1,a,b)])
    add(m,vs,fs)


def finish():
    obj = None
    for key, (verts,faces) in batches.items():
        g = bpy.data.meshes.new(key)
        g.from_pydata(verts,[],faces)
        assert not g.validate(), key
        g.update()
        g.materials.append(mats[key])
        part = bpy.data.objects.new(key,g)
        bpy.context.collection.objects.link(part)
        part.select_set(True)
        if obj is None:
            obj = part
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    obj.name = obj.data.name = slug.capitalize() + "Hall"
    obj.data.calc_loop_triangles()
    print("HALL",slug,"triangles",len(obj.data.loop_triangles),"materials",len(obj.material_slots),flush=True)


def floor():
    slab("joint",(0,-.076,0),(26.6,.10,22.8))
    # 1 m tiles with actual reveals. Slightly different satin finishes.
    for x in range(-13,13):
        for z in range(-11,11):
            parity = ((x//2+z//2)%2 if idx in (0,3) else (x+z)%2)
            slab("tile" if parity else "tile2",(x+.5,-.014,z+.5),(.993,.028,.993))
    for axis, distance, span in ((0,9.64,23.28),(pi/2,11.64,19.14)):
        for s in (-1,1):
            basis(axis)
            for offset,w in ((0,.052),(.122,.012)):
                slab("metal",(0,.001,s*(distance+offset)),(span,.002,w))
    basis()
    # Flush centre medallion with a compass and radiating hour marks, revealed by cleanup.
    for r in (2.70,2.82):
        for j in range(96):
            a,b = tau*j/96,tau*(j+1)/96
            u,v = X*cos(a)+Z*sin(a),X*cos(b)+Z*sin(b)
            quad("metal",u*r+.002*Y,u*(r-.032)+.002*Y,v*(r-.032)+.002*Y,v*r+.002*Y)
    for i in range(32):
        basis(tau*i/32)
        slab("metal",(0,.001,2.48 if i%4==0 else 2.56),(.036,.002,.28 if i%4==0 else .12))
        if i%4==0:
            tip = 2.18 if i%8==0 else 1.45
            for side,m in ((-1,"panel"),(1,"metal")):
                add(m,[(0,.002,.30),(.22*side,.002,.62),(0,.002,tip)],[(0,1,2) if side<0 else (2,1,0)])
    basis()


def facade():
    # Low dado, continuous handrail, inset panel mouldings, pilasters and canopy seats.
    for angle,center,width,n in ((0,(0,0,-11),26,7),(pi,(0,0,11),26,7),
                                  (pi/2,(-13,0,0),22,6),(-pi/2,(13,0,0),22,6)):
        basis(angle,center)
        pitch = width/n
        gallery = idx == 0 and angle == -pi/2
        dado_length = width - 2*pitch if gallery else width
        slab("iron",(0,.48,-.14),(dado_length,.96,.28))
        for h,d,b,m in ((.10,.13,.20,"panel"),(.23,.15,.033,"metal"),(.91,.16,.06,"metal"),
                        (.99,.18,.105,"panel"),(7.37,.15,.3,"iron"),(7.22,.23,.063,"metal"),
                        (7.66,.2,.29,"panel"),(7.88,.27,.16,"iron")):
            slab(m,(0,h,.026),(dado_length if h < 2 else width,b,d*2),.012)
        for k in range(n):
            x = (k+.5)*pitch-width/2
            passage = gallery and k in (0,n-1)
            for s in (() if passage else (-1,1)):
                u = x+s*pitch*.223
                slab("panel",(u,.56,.024),(pitch*.42,.505,.06),.029)
                slab("iron",(u,.56,.06),(pitch*.37,.397,.026),.01)
                slab("panel",(u,.56,.079),(pitch*.35,.337,.026),.01)
                for m in (-1,1):
                    spar("metal",(u+m*pitch*.14,.56,.09),(u+m*pitch*.14,.56,.105),.026,8)
            if idx in (0,1,5):
                radius = pitch/2-.17
                for y,r,thick,mat in ((5.15,radius,.095,"iron"),(5.15,radius-.13,.028,"metal")):
                    arc(mat,(x,y,.03),r,thick,0,pi,count=24)
                    for side in (-1,1):
                        spar(mat,(x+r*side,0 if passage else 1,.03),(x+r*side,y,.03),thick)
                for j in range(1,6):
                    theta = pi*j/6
                    spar("metal",(x,5.15,.03),(x+(radius-.12)*cos(theta),5.15+(radius-.12)*sin(theta),.03),.026)
                slab("iron",(x,5.15,.024),(pitch-.29,.092,.093))
                spar("metal",(x,5.15,.035),(x,5.15,.142),.136,12)
                if idx==1:
                    spar("iron",(x,.98,0),(x,5.16,0),.032)
                    slab("iron",(x,3.3,0),(pitch-.3,.07,.07))
            else:
                for s in (-1,1):
                    u = x+s*(pitch*.5-.14)
                    for y,v in ((1,1),(7.24,-1)):
                        spar("iron",(u,y,0),(u-.64*s,y,0+0.001),.06)
                        spar("iron",(u,y+v*.76,0),(u-.64*s,y,0),.085)
                slab("panel",(x,6.99,.036),(pitch*.82,.255,.168),.05)
                slab("glow" if k%2 else "accent",(x,6.985,.135),(pitch*.64,.074,.036),.012)
        for k in range(n+1):
            x = k*pitch-width/2
            if k==n:
                continue
            slab("iron",(x,4,0),(.268,8,.38),.026)
            slab("panel",(x,3.9,.186),(.221,6.32,.088),.03)
            for s in (-1,1):
                slab("metal",(x+s*.086,3.94,.231),(.024,5.99,.017))
            for h,w,b,m in ((.49,.46,.98,"iron"),(.94,.50,.12,"metal"),(1.06,.40,.12,"panel"),
                             (6.92,.38,.18,"metal"),(7.08,.56,.16,"iron")):
                slab(m,(x,h,.122),(w,b,w),.027)
            # Full depth diffuser with wall plate and two end caps.
            slab("iron",(x,3.12,.254),(.31,1.32,.18),.058)
            for h in (2.62,3.62):
                slab("metal",(x,h,.37),(.28,.1,.25),.026)
            spar("glow",(x,2.65,.392),(x,3.59,.392),.091,10)
    basis()

def roof():
    # Ribbed barrel vault. Glazed lanterns in the conservatory and finale.
    for j in range(12):
        t,u = pi*j/12,pi*(j+1)/12
        a,b = V((13.15*cos(t),7.93+3.4*sin(t),0)),V((13.15*cos(u),7.93+3.4*sin(u),0))
        if idx not in (1,5) or j in (0,11):
            quad("panel" if j%3==0 else "iron",a-11.1*Z,a+11.1*Z,b+11.1*Z,b-11.1*Z)
        spar("metal" if idx in (0,1,5) else "panel", a-11.12*Z,a+11.12*Z,.052)
        for z in (-11,-7.33,-3.67,0,3.67,7.33,11):
            spar("iron",a+z*Z,b+z*Z,.134)
            if idx in (3,4,5) or z in (-7.33,7.33):
                spar("glow" if z<0 else "accent",a+z*Z-.14*Y,b+z*Z-.14*Y,.027,6)
    for z in (-7.33,0,7.33):
        if idx == 0:
            continue  # hotel_chandelier.glb hangs here.
        if idx == 5:
            # Two staggered tiers of faceted opaline pendants on a brass crown.
            spar("metal",(0,11.33,z),(0,6.27,z),.065)
            for k,r in enumerate((1.52,.89)):
                h = 7.08-.68*k
                arc("metal",(0,h,z),r,.069,horizontal=True)
                arc("glow",(0,h-.093,z),r,.025,horizontal=True)
                for j in range(24):
                    u = X*cos(j*tau/24)+Z*sin(j*tau/24)
                    p = V((0,h,z))+r*u
                    if j%6==0:
                        spar("metal",(0,h+.85,z),p,.038)
                    spar("metal",p,p-Y*.29,.022,6)
                    gem("white" if j%2 else "glow",p-Y*.45,.109,2.8 if j%2 else 2.0,6)
            gem("accent",(0,5.96,z),.24,1.72)
        elif idx in (3,4):
            for x in (-6.575,6.575):
                for i in (-1,1):
                    spar("iron",(x,10.89,z+i*.02),(x+i*1.15,7.6,z),.036)
                arc("iron",(x,7.6,z),1.15,.134,horizontal=True)
                arc("glow" if x>0 else "accent",(x,7.49,z),1.15,.06,horizontal=True)
        else:
            for s in (-1,1):
                x = s*9.30
                spar("iron",(x,10.34,z),(x,6.43,z),.037)
                spar("metal",(x,6.9,z),(x,6.49,z),.13,12,.59)
                spar("glow",(x,6.49,z),(x,6.39,z),.55,16)


def landscape():
    # Distant geometry is layered in depth. A horizon skirt below the windows
    # covers the parallax seen from right up against a handrail.
    for j in range(64):
        a,b = j*tau/64,(j+1)*tau/64
        u,v = V((cos(a),0,sin(a))),V((cos(b),0,sin(b)))
        quad("sky",64*u-Y*10,64*v-Y*10,64*v+Y*35,64*u+Y*35)
        quad("sky",64*u+Y*35,64*v+Y*35,64*v+Y*71,64*u+Y*71)
        add("sky",[64*u+Y*71,64*v+Y*71,Y*71],[(0,1,2)])
        add("water" if idx in (0,2) else "far",[64*u-Y*1.2,64*v-Y*1.2,-Y*1.2],[(2,1,0)])
    for n in range(4):
        basis(n*pi/2)
        if idx in (0,2):
            for i in range(52):
                x = (i-25.5)*1.48
                w = rand.uniform(1.1,2.1)
                h = rand.uniform(2,8 if idx==0 else 4)
                z = -rand.uniform(32,40)
                if idx == 0:
                    # hotel_skyline.glb stands here. Keep the window draws so
                    # the glints on the water stay where they were.
                    for _ in range(1,int(h)-1):
                        rand.random()
                    continue
                slab("far",(x,h/2-1,z),(w,h,1.7))
                if i%4==0:
                    spar("iron",(x,h-1,z),(x,h+.55,z),.039)
                for y in range(1,int(h)-1):
                    if rand.random()<.4:
                        slab("white",(x,y,z+.868),(w*.58,.18,.05))
            for i in range(130):
                x,z = rand.uniform(-27,27),rand.uniform(-32,-13.6)
                slab("white" if i%9==0 else "far",(x,-1.16,z),(rand.uniform(.3,2.9),.02,.046))
        if idx in (1,5):
            for k in range(17):
                x,z = (k-8)*4.5,-rand.uniform(26,37)
                h = rand.uniform(5,14)
                p = V((x,h,z))
                for i in range(8):
                    a,b = i*pi/4,(i+1)*pi/4
                    u = V((x+cos(a)*8,-1.25,z+sin(a)*8))
                    v = V((x+cos(b)*8,-1.25,z+sin(b)*8))
                    e,f = p.lerp(u,.27+.09*(i%2)),p.lerp(v,.27+.09*((i+1)%2))
                    add("white",(p,f,e),[(0,1,2)])
                    quad("far",e,f,v,u)
            # Preserve all three random draws per retired proxy, keeping
            # subsequent peaks, stars and Winter vines in their exact places.
            for _ in range(28):
                rand.uniform(-18,18)
                rand.uniform(15.7,21)
                rand.uniform(2.1,7.4)
            if idx == 5:
                from aurora_grove import grove
                grove(sys.modules[__name__], n)
        if idx>=3:
            for i in range(200):
                x,y,z = rand.uniform(-33,33),rand.uniform(-.5,38),rand.uniform(-40,-29)
                if idx==3 and n==3:
                    z = z*.18-44.3  # East stars behind the skyline, unchanged RNG stream.
                gem("white" if i%6 else "glow",(x,y,z),rand.uniform(.016,.084),1.26,4)
    basis()


def encore_roof():
    """East only. Local x faces screen-right (+world Z), depth runs down -Z."""
    # Punch a single guest box through the empty upper stands, leaving the
    # original seats and equalizer at both ends. Low central bars have a
    # solid backing under the sightline, clear of the iron rail at 13m.
    for row in range(9):
        d = -15.5-.63*row
        y = .9+.68*row
        for u,span in (((-15.475,12.05),(15.475,12.05)) if row else ((0,43),)):
            slab("iron",(u,y,d),(span,.75,.74))
            slab("glow" if row%3==0 else "accent",(u,y+.27,d+.39),(span-.16,.061,.066))
        for i in range(-29,30):
            if not row or abs(i)>=14:
                slab("panel" if (i//6+row)%2 else "far",(i*.7,y+.66,d),(.55,.63,.36))
    slab("iron",(0,1.27,-13.95),(9.1,1.38,.15))
    for i in range(-20,21):
        h = .36+3.2*(.5+.5*cos(i*.63))**1.66
        m = "accent" if i%2 else "glow"
        if abs(i)<=11:
            h = .18+.145*h
            slab(m,(i*.39,1.17+.5*h,-13.833),(.29,h,.09))
        else:
            slab(m,(i*.39,2.5+.5*h,-13.8),(.29,h,.11),.04)

    # The rooftop stage, beyond the front terrace. Use only static
    # finishes on the instruments, outside the Lens/Accent wave.
    slab("far",(0,.9,-24),(18.5,4,6))
    slab("iron",(0,2.92,-24),(18.85,.24,6.36))
    slab("metal",(0,2.84,-20.79),(18.5,.10,.08))
    for s in (-1,1):
        for x in (7.85,8.78):
            slab("iron",(x*s,6.1,-24),(.19,6.2,.29))
        for i in range(6):
            x = s*(7.85 if i%2 else 8.78)
            spar("metal",(x,3.1+i,-24),(s*16.63-x,4.1+i,-24),.066,4)
        # Three boxed line-array drivers hang under each end of the gantry.
        for i in range(3):
            y = 8.45-i*.83
            slab("iron",(6.92*s,y,-24),(1.26,.83,1.05))
            spar("metal",(6.92*s,y,-23.49),(6.92*s,y,-23.41),.34,8)
            spar("iron",(6.92*s,y,-23.41),(6.92*s,y,-23.35),.24,8)
    slab("iron",(0,9.15,-24),(18,.58,1.46))
    slab("metal",(0,9.33,-23.24),(18,.14,.09))
    for i in range(-6,7):
        slab("white",(i*1.37,9.05,-23.24),(.77,.12,.09))

    # The Quietest Guest has booked the roof. A loose monocle takes the
    # place of zero in 101 and the chain trails into the bandstand.
    slab("panel",(-3.76,6.78,-24),(4.92,4.2,.33))
    for x in (-5.42,-2.10):
        slab("white",(x,6.72,-23.78),(.23,2.39,.14))
        slab("white",(x,5.62,-23.78),(.88,.21,.14))
        spar("white",(x-.51,7.45,-23.78),(x,7.88,-23.78),.135,5)
    arc("white",(-3.76,6.72,-23.75),1.04,.119,count=22)
    arc("metal",(-3.76,6.72,-23.79),.82,.072,count=18)
    spar("white",(-4.34,6.82,-23.79),(-3.98,7.18,-23.79),.06,4)
    chain = [(-3.11,5.91),(-3.01,5.14),(-3.32,4.49),(-3.92,4.04),(-4.84,3.94),(-5.37,4.11)]
    for a,b in zip(chain,chain[1:]):
        spar("metal",(*a,-23.68),(*b,-23.68),.064,5)
    gem("white",(-5.37,4.11,-23.68),.178,1.47,6)

    # Kick drum, rim, raised cymbals and a pair of raked sticks. Leave
    # negative space above them to keep the silhouettes legible from below.
    for x,y,r in ((3.13,4.17,1.13),(2.38,5.69,.52),(3.65,5.78,.49)):
        if r<1:
            spar("iron",(3.13,4.53,-22.91),(x,y,-22.91),.084,5)
        for m,z,radius in (("metal",-23.22,r),("iron",-22.61,.88*r),("white",-22.55,.69*r)):
            spar(m,(x,y,z),(x,y,z+(.61 if m=="metal" else .06)),radius,12)
    for x,y in ((1.48,6.36),(4.96,6.59)):
        spar("iron",(x,3.04,-23.1),(x,y+.2,-23.1),.084,6)
        spar("white",(x,y,-23.1),(x,y+.18,-23.1),.87,10,.14)
    for s in (-1,1):
        spar("iron",(3.10-s*.44,5.89,-23.14),(3.10-s*.44,5.94,-23.61+s*.12),.095,5)
        spar("metal",(3.10-s*.44,5.94,-23.61+s*.12),(3.10+s*.8,7.49,-23.61+s*.12),.081,5)
        gem("white",(3.10+s*.8,7.49,-23.61+s*.12),.142,1.16,6)

    # Broken rooftop silhouettes and sparse hotel windows, well behind
    # the band. Keep the throw to the sky clear above the main truss.
    for i,height in enumerate((13,18,9,11,6,8,5,13,9,17,12)):
        x = 4.4*(i-5)
        z = -40.5-(i%3)*3.0
        slab("far",(x,.5*height-1,z),(4.02,height,2.7))
        slab("panel",(x,height-.63,z),(2.73,.74,1.9))
        if height>=13:
            spar("metal",(x,height-.26,z),(x,height+2.5,z),.085,5)
            gem("white",(x,height+2.5,z),.154,1.4,5)
        for j in range(3,height-1,3):
            x0 = x+(.63 if (i+j)%2 else -.63)
            quad("white",(x0-.77,j,z+1.38),(x0+.77,j,z+1.38),
                 (x0+.77,j+.25,z+1.38),(x0-.77,j+.25,z+1.38))


def landmark():
    if idx==0:
        spar("glow",(0,11.25,-42),(0,11.25,-41.86),5.5,72)
        for i in range(23):
            phi = i*pi/22
            r = 6.1
            u = X*cos(phi)+Y*sin(phi)
            spar("white",V((0,11.25,-41.9))+u*r,V((0,11.25,-41.9))+u*(r+1.12+.51*(i%2)),.07)
    if idx==1:
        # A winter garden's luminous brass orrery clock.
        p = V((0,5.6,-11.53))
        for r,m in ((1.98,"iron"),(1.8,"metal"),(1.42,"glow")):
            arc(m,p,r,.061,count=48)
        for j in range(12):
            u = X*cos(j*tau/12)+Y*sin(j*tau/12)
            spar("metal",p+1.51*u,p+1.96*u,.063,6)
        for x in (-.8,.8):
            spar("iron",p+X*x+Y*1.78,(x,8.4,-11.53),.05)
        for x,y in ((-.89,.54),(.46,1.21)):
            spar("iron",p,p+X*x+Y*y,.094)
        spar("metal",p-.12*Z,p+.19*Z,.17,16)
        # Preserve the canopy vine lengths after retiring the old hedge.
        # Four walls, sixteen clumps, twelve blades, three coordinates.
        for _ in range(4 * 16 * 12 * 3):
            rand.random()
    if idx==2:
        # Harbor beacon, promenade rail and two cantilever container cranes.
        for j in range(5):
            spar("white" if j%2==0 else "metal",(0,j*1.74-1,-22),(0,(j+1)*1.74-1,-22),1.65-j*.13,18,1.52-j*.13)
        for y,r,h,m in ((7.7,1.44,.24,"iron"),(8.44,.89,1.32,"accent"),(9.15,1.23,.15,"iron")):
            spar(m,(0,y-h/2,-22),(0,y+h/2,-22),r,18)
        spar("metal",(0,9.2,-22),(0,10.3,-22),1.22,18,.1)
        for j in range(8):
            u = X*cos(j*pi/4)+Z*sin(j*pi/4)
            spar("iron",V((0,7.77,-22))+u*.9,V((0,9.2,-22))+u*.9,.064)
        for s in (-1,1):
            p = V((s*11,9,-23))
            for v in (-1,1):
                spar("metal",p,(s*11+v*3,-1,-23),.34)
                spar("iron",p+Y*3,p+X*v*6,.047)
            spar("metal",p-7*X,p+7*X,.32)
            spar("metal",p,p+3*Y,.22)
            for v in (-1,1):
                spar("iron",p-X*s*4+X*.59*v,p-X*s*4+X*.59*v-Y*4,.032)
            slab("panel",p-X*s*4-Y*4.57,(2.72,1.14,1.18),.09)
            for j in range(8):
                slab("metal",p-X*s*4-Y*4.57+X*(j-3.5)*.32+Z*.604,(.056,1,.05))
    if idx==3:
        for k in range(4):
            basis(k*pi/2)
            if k==3:
                encore_roof()
                continue
            for row in range(9):
                z = -15.5-row*.63
                y = .9+row*.68
                slab("iron",(0,y,z),(43,.75,.74))
                slab("glow" if row%3==0 else "accent",(0,y+.27,z+.39),(42,.061,.066))
                for j in range(-29,30):
                    slab("panel" if (j//6+row)%2 else "far",(j*.7,y+.66,z),(.55,.63,.36))
            for i in range(-20,21):
                h = .36+3.2*(.5+.5*cos(i*.63))**1.66
                slab("accent" if i%2 else "glow",(i*.39,h/2+2.5,-13.8),(.29,h,.11),.04)
        basis()
        for r,m in ((2.61,"iron"),(2.48,"glow"),(2.11,"accent")):
            arc(m,(0,4.86,-12.7),r,.127,count=64)
        spar("iron",(0,4.86,-12.98),(0,4.86,-12.78),2.54,64)
        for j in (-1,0,1):
            spar("white",(j*.79-.4,4.14,-12.61),(j*.79+.4,5.58,-12.61),.169)
        for s in (-1,1):
            spar("iron",(s*1.2,6.96,-12.7),(s*1.2,8.1,-12.7),.08)
            spar("iron",(s*1.2,8.1,-12.7),(s*1.2,8.1,-11),.08)
    if idx==4:
        # Gas giant with real occlusion of the far half of its rings.
        p = V((0,8.1,-27))
        for i in range(28):
            a,b = (i/28-.5)*pi,((i+1)/28-.5)*pi
            for j in range(56):
                def surface(t,u):
                    return p+6*(X*cos(t)*cos(u)+Y*sin(t)+Z*cos(t)*sin(u))
                u,v = j*tau/56,(j+1)*tau/56
                quad(("ice","panel","ice","ice","violet","violet","panel")[i%7],
                     surface(a,u),surface(b,u),surface(b,v),surface(a,v))
        for i in range(7):
            r = 7+i*.54
            for j in range(84):
                a,b = j*tau/84,(j+1)*tau/84
                u,v = [(X*.955+Y*.295)*cos(t)+(Z*.978-Y*.206+X*.065)*sin(t) for t in (a,b)]
                quad("accent" if i in (0,5) else "white",p+u*r,p+v*r,p+v*(r+.37),p+u*(r+.37))
        for s in (-1,1):
            for r,m in ((3.13,"panel"),(2.95,"glow")):
                arc(m,(s*8,4.17,-11.71),r,.083,count=48)
            spar("iron",(s*8,7.27,-11.71),(s*8,8,-11.71),.2)
    if idx==5:
        for i in range(17):
            x = (i-8)*1.27
            base = V((x,.14,-12.92))
            height = 2.52+2.46*(.5+.5*cos(x*1.11))
            spar("panel",base,base+Y*height,.51,6,.34)
            spar("glow" if i%2 else "accent",base+Y*height,base+Y*(height+1.05),.34,6,.005)
            spar("metal",base+.93*Y*height,base+.97*Y*height,.39,6)

def interior():
    """Bespoke interior hardware set above the 4.5 m sweep envelope."""
    if idx==0:
        # Pleated half-swags with twin bullion hems. Keep the centre sun window open.
        for angle,center,width,n in ((0,(0,0,-11),26,7),(pi,(0,0,11),26,7),
                                      (pi/2,(-13,0,0),22,6),(-pi/2,(13,0,0),22,6)):
            basis(angle,center)
            step = width/n
            for j in range(n):
                x = (j+.5)*step-width/2
                if abs(x)<.1:
                    continue
                for i in range(24):
                    def pleat(k,v):
                        t = k/24
                        return (x+(t-.5)*(step-.32),7.18-v*(.92-.44*sin(pi*t)),
                                .15+.10*(k%2)+v*.10)
                    quad("velvet",pleat(i,1),pleat(i+1,1),pleat(i+1,0),pleat(i,0))
                    for v,th in ((1,.021),(.9,.013)):
                        spar("metal",pleat(i,v),pleat(i+1,v),th,4)
                for s in (-1,1):
                    end = V((x+s*(step/2-.16),6.28,.25))
                    spar("metal",end,end-Y*.34,.018,6)
                    gem("metal",end-Y*.39,.078,1.92,6)
        basis()
    if idx==1:
        for x in (-.8,.8):
            spar("iron",(x,8.4,-11.53),(x,7.8,-11),.069)
        # A pair of canopy rails bolted into each barrel rib. Suspend planters
        # and trails from the rails, with leaf cards folded along the midrib.
        for s in (-1,1):
            x = 11.38*s
            spar("metal",(x,9.48,-11),(x,9.48,11),.095)
            for z in (-7.33,-3.67,0,3.67,7.33):
                spar("iron",(x,9.62,z),(x,6.91,z),.034)
                spar("metal",(x,6.92,z),(x,7.33,z),.43,14,.83)
                spar("iron",(x,7.33,z),(x,7.39,z),.86,14)
                for i in range(13):
                    a = tau*i/13
                    u,v = X*cos(a)+Z*sin(a),X*sin(a)-Z*cos(a)
                    h = rand.uniform(1.1,2.1)
                    p = V((x,7.38,z))+.76*u
                    for k in range(5):
                        q = p+u*(.23 if k==0 else .018)-Y*(h*.2)
                        spar("foliage",p,q,.019,4)
                        side = (-1)**k
                        tip = p+v*.31*side+u*.14-Y*.24
                        mid = (p+tip)*.5
                        for d in (-1,1):
                            leaf = mid+(v*side+Y)*d*.105+u*.035
                            add("leaf" if k%3 else "panel",[p,tip,leaf],[(0,1,2)])
                        p = q
    if idx==2:
        # Suspended nautical signal bunting and tensioners along the side bays.
        for s in (-1,1):
            basis(s*pi/2,(-s*13,0,0))
            for j in range(6):
                x = -11+22*j/6
                def tether(t):
                    return V((x+22*t/6,6.7-.63*sin(pi*t),.35))
                for t in (0,1):
                    p = tether(t)
                    spar("metal",p,p-.19*Z,.055)
                for k in range(12):
                    a,b = tether(k/12),tether((k+1)/12)
                    spar("white",a,b,.018,4)
                    if k%2==0:
                        tip = (a+b)*.5-Y*.52+Z*.06
                        add(("metal","white","panel")[k%3],[a,b,tip],[(2,1,0)])
                for i in range(4):
                    arc("white" if i%2 else "metal",(x+1.83,1.46,.26),.421,.107,
                        i*pi/2,(i+1)*pi/2,count=10)
                for dx in (-.26,.26):
                    spar("iron",(x+1.83+dx,.97,.03),(x+1.83+dx,1.17,.29),.048)
        basis()
        for z in (-7.33,0,7.33):
            slab("panel",(0,7.98,z),(26,.18,.21),.045)
            for j in range(-5,5):
                a,b = V((j*2,8,z)), V((j*2+1,10.46-.016*(j*2+1)**2,z))
                spar("metal",a,b,.055,6)
                spar("metal",b,a+X*2,.055,6)
            for j in range(-5,5):
                a,b = j*2-1,min(9,j*2+1)
                if a>=-9:
                    spar("panel",(a,10.46-.016*a*a,z),(b,10.46-.016*b*b,z),.106)
    if idx==3:
        # Twin suspended stage trusses with monitor pods and inset optics.
        for z in (-7.33,3.67):
            for y in (6.48,6.96):
                spar("panel",(-13,y,z),(13,y,z),.07)
            for j in range(-13,13):
                spar("metal",(j,6.48,z),(j+.5,6.96,z),.037,5)
                spar("metal",(j+.5,6.96,z),(j+1,6.48,z),.037,5)
            for x in (-10,-8,-6,-4,4,6,8,10):
                spar("iron",(x,6.64,z),(x,6.1,z),.084)
                p = V((x,6.06,z))
                tilt = V((-.33*x/10,-.56,.77))
                spar("iron",p-.19*tilt,p+.35*tilt,.27,12,.36)
                spar("glow" if x>0 else "accent",p+.35*tilt,p+.38*tilt,.286,12)
    if idx==4:
        for s in (-1,1):
            spar("iron",(s*8,8,-11.71),(s*8,7.9,-11),.17)
        # Nested observation hatches with external retaining plates and work lamps.
        for s in (-1,1):
            basis(s*pi/2,(-s*13,0,0))
            for x in (-7.33,0,7.33):
                for r,t,m in ((2.86,.21,"panel"),(2.62,.043,"glow"),(2.53,.051,"metal")):
                    arc(m,(x,4.11,.61),r,t,count=48)
                for j in range(12):
                    u = X*cos(j*tau/12)+Y*sin(j*tau/12)
                    p = V((x,4.11,.61))+u*2.84
                    spar("metal",p,p+Z*.236,.088,8)
                    if j in (3,9):
                        spar("panel",p,p+u*.41-Z*.46,.119,8)
        basis()
    if idx==5:
        # Hanging crystal crown, threaded through the lower chandelier spar.
        for z in (-7.33,0):
            for i in range(17):
                p = V((2.35*cos(i*tau/17),7.22,z+2.35*sin(i*tau/17)))
                spar("metal",p,V((0,8.6,z)),.023)
                gem("white" if i%2 else "accent",p,.16,4.4 if i%2 else 2.56,6)
            arc("metal",(0,7.22,z),2.35,.058,horizontal=True)



def preview():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.eevee.taa_render_samples = 5
    scene.world = bpy.data.worlds.new("Ambient")
    scene.world.color = (.26,.25,.24)
    light = bpy.data.lights.new("Fill","SUN")
    light.energy = 1.3
    light.use_shadow = False
    sun = bpy.data.objects.new("Fill",light)
    scene.collection.objects.link(sun)
    sun.rotation_euler = (.53,-.62,.14)
    for x in (-6,6):
        for z in (-6,6):
            lamp = bpy.data.lights.new("Panel","POINT")
            lamp.energy = 1150
            lamp.shadow_soft_size = 2
            obj = bpy.data.objects.new("Panel",lamp)
            scene.collection.objects.link(obj)
            obj.location = point((x,5.6,z))
    cam = bpy.data.cameras.new("Player")
    cam.sensor_fit = "VERTICAL"
    cam.angle_y = radians(77)
    eye = bpy.data.objects.new("Player",cam)
    scene.collection.objects.link(eye)
    scene.camera = eye
    eye.location = point((0,1.64,8))
    eye.rotation_euler = (pi/2+.05,0,0)
    scene.render.filepath = str(PREVIEW / (slug + ".png"))
    bpy.ops.render.render(write_still=True)


def build(i):
    global idx,slug,rand,batches,mats
    idx = i
    bpy.ops.wm.read_factory_settings(use_empty=True)
    basis()
    rand = Random(137+i)
    batches = defaultdict(lambda: ([],[]))
    slug,tile,iron,panel,metal,white,glow,accent,horizon,zenith,far = PALETTES[i]
    alternate = bytes(int(c*.936) for c in bytes.fromhex(tile)).hex()
    mats = {
        "tile": material("Satin paving",tile,.13,.38),
        "tile2": material("Satin paving shade",alternate,.13,.4),
        "joint": material("Expansion joint",iron,.05,.74),
        "iron": material("Iron",iron,.27,.48),
        "panel": material("Enamel",panel,.14,.39,.14),
        "metal": material("Alloy",metal,.52,.31,.14),
        "white": material("Ivory",white,.05,.53,.38),
        "glow": material("Lens",glow,.02,.41,1.15),
        "accent": material("Accent",accent,.04,.43,1.0),
        "far": material("Distance",far,.01,.82,.44),
        "sky": material("Horizon",horizon,.0,.97,.77),
        "water": material("Tide",zenith,.04,.38,.41),
        "ice": material("Hydrogen bands","56aaff",.22,.5,.42),
        "violet": material("Ultraviolet bands","a39ce3",.15,.64,.41),
        "velvet": material("Silk velvet","9d3040",.09,.66,.18),
        "leaf": material("Trailing vines","70ad62",.0,.64,.12),
        "foliage": material("Fir","214554",.0,.76,.21),
    }
    floor()
    facade()
    roof()
    landscape()
    landmark()
    interior()
    if idx == 0:
        from sunrise_gallery import gallery
        gallery(sys.modules[__name__])
    elif idx == 1:
        from winter_terrace import snowbell
        snowbell(sys.modules[__name__])
    elif idx == 2:
        from parcel_pier import packet_house
        packet_house(sys.modules[__name__])
    elif idx == 4:
        from orbital_instruments import wake_up_call
        wake_up_call(sys.modules[__name__])
    finish()
    bpy.ops.export_scene.gltf(filepath=str(OUT / (slug + ".glb")), export_format="GLB",
                              export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)
    if "--previews" in sys.argv:
        preview()


if __name__ == "__main__":
    if "--scratch" in sys.argv:
        OUT = PREVIEW / "scratch"
    OUT.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    singles = {"--sunrise-only": 0, "--winter-only": 1, "--ocean-only": 2, "--arena-only": 3, "--orbit-only": 4, "--aurora-only": 5}
    selected = next(((index,) for key, index in singles.items() if key in sys.argv), range(6))
    for n in selected:
        build(n)
