"""Guest keys and Winter Garden tonics. Run in Blender 5.3, e.g.

blender -b --factory-startup --python-exit-code 1 -P scripts/blender/room_keys_and_juices.py
Append -- key_107 winter_juice_leaf to rebuild a subset.

Design dimensions are millimetres in game axes. Keys hang along Y with
their teeth to the right. Their two faces are visible on the rotating pickup.
"""
import json
from math import cos, sin, pi, tau, radians
from pathlib import Path
import struct
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector as V

sys.dont_write_bytecode = True
SCRIPT = Path(__file__).resolve()
sys.path.insert(0, str(SCRIPT.parent))
from hero_winter_ocean_neon_w2 import Model, finish, X, Y, Z, SIDES  # noqa: E402

OUT = SCRIPT.parents[2] / "assets/props"
O = V((0, 0, 0))
B = 82
C = B * Y

# Warm highlights on the edges, darker cast metal in the recesses.
gold = finish("Gilded edges", "FFDC86", .64, .23, .14)
brass = finish("Spun brass", "E79B3F", .69, .29, .10)
bronze = finish("Foundry bronze", "A14B26", .61, .39, .08)
ink = finish("Obsidian", "191B2C", .46, .26)
navy = finish("Night train lacquer", "132C50", .31, .21, .07)
teal = finish("Sounding blue", "046373", .32, .20, .14)
patina = finish("Verdigris", "318E83", .53, .36, .13)
jade = finish("Malachite", "038A60", .25, .21, .18)
mint = finish("Chrysoprase", "44EBA7", .15, .19, .35)
ice = finish("Mint opal", "C1FFEC", .12, .18, .51)
blue = finish("Ceylon sapphire", "355CF8", .23, .17, .36)
violet = finish("Amethyst", "A65BFF", .18, .2, .40)
cyan = finish("Arc light", "34EFFF", .10, .22, .88)
pink = finish("Hot pink neon", "FF258A", .17, .2, .82)
red = finish("Signal red", "CA1737", .27, .21, .25)
fire = finish("Amber glass", "FF7113", .1, .17, .68)
lemon = finish("Candlelight", "FFE183", .1, .22, .68)
cream = finish("Eggshell", "FFF0CF", .06, .29, .12)


def radial(a):
    return X*cos(a) + Y*sin(a)


def angles(n, phase=0):
    return [phase + i*tau/n for i in range(n)]


def bez(a, b, c, d, steps=12):
    a, b, c, d = map(V, (a, b, c, d))
    return [a*(1-t)**3 + 3*b*t*(1-t)**2 + 3*c*t*t*(1-t) + d*t**3
            for t in (i/steps for i in range(steps+1))]


class Jewel(Model):
    def plate(self, points, depth, mat, z=0, bevel=1):
        """Chamfer the perimeter of a die-cut silhouette, including inner corners."""
        bm = bmesh.new()
        face = bm.faces.new([bm.verts.new((x, y, z-depth/2)) for x, y in points])
        face.normal_update()
        if face.normal.z > 0:
            face.normal_flip()
        result = bmesh.ops.extrude_face_region(bm, geom=[face])
        verts = [v for v in result["geom"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, verts=verts, vec=Z*depth)
        if bevel:
            bmesh.ops.bevel(bm, geom=list(bm.edges)+list(bm.verts), segments=1,
                            offset=min(bevel, depth*.32), clamp_overlap=True)
        bm.verts.index_update()
        self.add([v.co for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], mat)
        bm.free()

    def panel(self, x, y, w, h, depth, mat, z=0, bevel=1):
        self.plate([(x+i*w/2, y+j*h/2) for i, j in [(-1,-1),(1,-1),(1,1),(-1,1)]],
                   depth, mat, z, bevel)

    def pipe(self, path, r, mat, loop=False, n=7):
        # Transport the section frame through bends without sudden half twists.
        p = list(map(V, path))
        first = (p[1]-p[-1 if loop else 0]).normalized()
        u = first.cross(Z if abs(first.z)<.94 else X).normalized()
        rings = []
        for i, v in enumerate(p):
            t = (p[(i+1)%len(p) if loop else min(len(p)-1,i+1)]
                 - p[i-1 if loop else max(i-1,0)]).normalized()
            u = (u - t*u.dot(t)).normalized()
            w = t.cross(u)
            radius = r[i] if isinstance(r, (list,tuple)) else r
            rings.append([v+radius*(u*cos(a)+w*sin(a)) for a in angles(n)])
        self.loft(rings, mat, True, loop=loop)

    def hoop(self, center, r, wire, mat, normal=Z, n=36):
        self.ring(center, r, wire, mat, normal.normalized(), n)

    def bead(self, p, r, mat, squash=1):
        self.oval(p, (r,r,r*squash), mat, 10, 6)

    def stone(self, p, rx, ry, h, mat, n=8, accent=None):
        # Two opposed brilliant cuts joined at the girdle.
        p = V(p)
        ring = [X*rx*cos(a)+Y*ry*sin(a) for a in angles(n,pi/2)]
        verts = [p+v for v in ring]
        faces = []
        for s in SIDES:
            base = len(verts)
            verts.extend(p+.61*v+s*h*.76*Z for v in ring)
            verts.append(p+s*h*Z)
            faces.extend((i,(i+1)%n,base+(i+1)%n,base+i) for i in range(n))
            faces.extend((base+i,base+(i+1)%n,base+n) for i in range(n))
        self.add(verts, faces, mat)
        if accent:
            if accent not in self.materials:
                self.materials.append(accent)
            for j in range(0,4*n,2):
                self.face_finishes[-1-j] = self.materials.index(accent)

    def leaf(self, a, b, width, mat, vein=gold):
        a, b = V(a), V(b)
        u = (b-a).cross(Z).normalized()
        mid = a.lerp(b,.47)
        edge = [a, a.lerp(b,.24)+u*width*.72, mid+u*width,
                a.lerp(b,.72)+u*width*.74, b, a.lerp(b,.72)-u*width*.74,
                mid-u*width, a.lerp(b,.24)-u*width*.72]
        self.add(edge+[mid+Z*width*.48,mid-Z*width*.48],
                 [(i,(i+1)%8,k) for k in (8,9) for i in range(8)], mat)
        if vein:
            for s in SIDES:
                self.pipe([a,mid+Z*s*width*.48,mid.lerp(b,.76)+Z*s*width*.12],
                          [width*.105,width*.095,.27], vein, n=5)

    def star(self, p, r, inside, tips, mat, d=3, phase=pi/2):
        self.plate([(p.x+cos(a)*v,p.y+sin(a)*v) for i,a in enumerate(angles(2*tips,phase))
                    for v in [inside if i%2 else r]], d, mat, p.z, min(.65,r*.05))

    def shaft(self, enamel, metal=brass, radius=10, top=31, flutes=6):
        # Turned ferrules, finial, and longitudinal inlaid reeds.
        r = radius
        self.turn(O, [(r*.60,-150),(r,-147),(r,-142),(r*.89,-140),(r*.89,-91),
                      (r*1.20,-87),(r*1.20,-84),(r,-80),(r,1),(r*1.38,6),
                      (r*1.38,14),(r*1.08,19),(r*.97,top)], metal, count=20)
        for y,w,h,m in [(-141,r+1,4,gold),(-89,r+2,4,gold),(-81,r+3,5,enamel),
                        (-77,r+2,3,gold),(1,r+3,4,gold),(9,r+5,10,enamel),(16,r+6,4,gold)]:
            self.disk(Y*y,w,h,m,count=18)
        for a in angles(flutes,pi/2):
            v = X*cos(a)+Z*sin(a)
            self.pipe([v*r*.86-Y*75,v*r-Y*67,v*r-Y*10,v*r*.86-Y*2],
                      [.5,1.8,1.8,.5],enamel,n=6)


def garden(k):
    k.shaft(jade)
    # A pointed conservatory roof rises behind the six branches of the snowflake.
    for s in SIDES:
        arch = bez((0,153,0),(s*25,129,0),(s*59,126,0),(s*54,72,0))
        arch += bez(arch[-1],(s*51,39,0),(s*21,22,0),(0,21,0))[1:]
        k.pipe(arch,6,jade)
        for z in SIDES:
            k.pipe([v+Z*z*5.6 for v in arch],1.65,gold,n=5)
        for a,b in [((8,20),(44,53)),((36,39),(63,77)),((42,48),(72,57))]:
            k.leaf((s*a[0],a[1],6),(s*b[0],b[1],6),10,mint if a[0]==36 else jade)
    for a in angles(6,pi/2):
        u,v = radial(a),radial(a+pi/2)
        k.rod(C+u*12,C+u*59,4.3,gold,2.6,8)
        for s in SIDES:
            k.rod(C+u*33,C+u*46+s*14*v,3.4,gold,2.1,7)
        k.stone(C+u*58,5,6,5,ice,6)
    k.hoop(C,21,4.3,brass)
    k.stone(C,19,19,14,ice,8,mint)
    k.rod((0,-132,0),(23,-103,0),3.2,brass)
    for y,w in [(-135,43),(-118,36),(-103,48)]:
        k.leaf((5,y,0),(w,y+10,0),9,ice,jade)
        k.rod((6,y-2,0),(w-5,y+5,0),3,gold)


def liner(k):
    k.shaft(teal)
    k.hoop(C,49,7,brass)
    for s in SIDES:
        k.hoop(C+s*6*Z,49,2.6,teal)
    for a in angles(8):
        v = radial(a)
        k.pipe([C+v*r for r in (12,38,48,56,63,69,71)],
               [5,3.1,5,4,6,5,2],brass,n=9)
        for s in SIDES:
            k.bead(C+v*49+Z*s*7,3.4,gold,.55)
    k.disk(C,34,10,teal,Z,32)
    k.hoop(C,34,3,gold)
    for s in SIDES:
        k.hoop(C+Y*21+Z*s*7,6,2.5,gold,n=18)
        k.panel(0,79,6,35,5,gold,s*7)
        k.panel(0,92,30,5,6,gold,s*7)
        k.plate([(-26,80),(-14,76),(-18,73),(0,64),(18,73),(14,76),(26,80),
                 (24,66),(21,69),(0,57),(-21,69),(-24,66)],5,gold,s*7)
        k.pipe(bez((-21,15,s*8),(-4,35,s*8),(5,0,s*8),(22,19,s*8)),3.5,teal)
        k.pipe(bez((-21,20,s*8),(-4,40,s*8),(5,5,s*8),(22,24,s*8)),1.6,ice)
    for y,w in [(-132,48),(-107,38)]:
        k.plate([(6,y-5),(w-11,y-5),(w-4,y+2),(w,y-1),(w+1,y+15),
                 (w-15,y+10),(w-10,y+7),(w-16,y+4),(6,y+4)],14,brass,bevel=1.6)
        k.panel(w-7,y+6,5,7,15,gold)


def synth(k):
    k.shaft(cyan,ink,11,flutes=5)
    k.star(C,76,38,8,pink,12)
    k.star(C,66,35,8,ink,14)
    k.disk(C,42,17,ink,Z,40)
    k.hoop(C,42,2.5,cyan)
    for s in SIDES:
        for r in (27,31,35,39):
            k.hoop(C+Z*s*8.6,r,1.05,violet if r==35 else navy)
        k.hoop(C+Z*s*9,23,2.4,pink)
        k.disk(C+Z*s*9,20,3,navy,Z)
        for i,h in enumerate([9,19,12,30,15,21,7]):
            k.panel((i-3)*4.7,B,3.1,h,3,cyan if i%2 else pink,s*11)
        k.panel(0,-35,4,60,3,pink,s*11)
    k.plate([(6,-96),(48,-96),(32,-112),(57,-112),(15,-144),
             (26,-123),(7,-123)],15,ink,bevel=1.7)
    k.plate([(7,-99),(41,-99),(25,-115),(49,-115),(21,-137),
             (31,-120),(7,-120)],17,cyan)


def forge(k):
    k.shaft(bronze,brass,12)
    for i,a in enumerate(angles(16)):
        u,v = radial(a),radial(a+pi/2)
        r = 72 if i%2==0 else 60
        outline = [C+u*x+v*y for x,y in [(36,-10),(53,-7),(r,5),(51,4),(39,10)]]
        k.plate([(p.x,p.y) for p in outline],12,brass if i%2 else gold,bevel=1.6)
    # Hammer marks are small, irregular, flat facets around the cast bezel.
    rim_start = len(k.faces)
    k.turn(C,[(35,-10),(44,-8),(48,0),(44,8),(35,10)],bronze,Z,32,
           modulation=lambda a,i,r,h:(r+sin(17*a+4*i)*1.25,h+cos(11*a-i)*.72))
    k.smooth[rim_start:] = [False]*(len(k.faces)-rim_start)
    for s in SIDES:
        k.hoop(C+Z*s*10,32,4,gold)
        k.hoop(C+Z*s*10,26,2.2,ink)
        for a in angles(12):
            k.bead(C+Z*s*10+radial(a)*39,2.9,brass)
    k.stone(C,26,26,20,fire,12)
    for s in SIDES:
        k.oval(C+s*Z*17,(13,13,5),lemon,16,8)
    k.plate([(-28,23),(27,23),(17,13),(10,11),(10,4),(-11,4),(-11,12),(-20,14)],
            27,bronze,bevel=2)
    k.panel(0,22,56,5,29,gold)
    for s in SIDES:
        k.star(Y*12+Z*s*15,13,10,9,brass,5)
        k.disk(Y*12+Z*s*18,6,3,ink,Z,12)
    k.panel(27,-101,46,11,16,bronze)
    for i in range(4):
        x = 17+10*i
        bottom = -140 if i in (0,3) else -131
        k.panel(x,(bottom-103)/2,7,-103-bottom,14,brass)
        k.panel(x,bottom,8,6,16,gold)
    for s in SIDES:
        k.panel(27,-101,38,3,2,fire,8*s)


def orrery(k):
    k.shaft(navy,top=29)
    k.hoop(C,60,5,brass,n=48)
    for s in SIDES:
        k.hoop(C+s*4*Z,60,1.7,gold,n=48)
        for a in angles(12):
            k.stone(C+radial(a)*60+Z*s*5,3,3,2,blue,6)
    # Compressed armillary hoops keep the key shallow enough to lay flat.
    for u,v in [(V((48,35,0)),V((-13,18,22))), (V((-38,46,0)),V((18,15,19)))]:
        k.pipe([C+cos(a)*u+sin(a)*v for a in angles(40)],2.8,gold,True)
    k.oval(C,(25,25,18),blue,24,14)
    axis = radial(.29+pi/2)
    k.rod(C-axis*59,C+axis*59,2,brass)
    for s in SIDES:
        k.bead(C+s*axis*25,4,gold)
        k.rod(C+V((32,26,7*s)),C+V((43,42,0)),1.6,gold)
    k.pipe([C+radial(.29)*cos(a)*39+radial(.29+pi/2)*sin(a)*9+Z*sin(a)*22
            for a in angles(44)],4.4,brass,True)
    for s in SIDES:
        k.star(C+Y*60+Z*s*6,14,5,4,gold,4)
        k.star(C+V((32,26,7*s)),10,3.5,4,lemon,4)
        for y in (-14,-38,-62):
            k.star(Y*y+Z*s*10,7,2.6,4,navy,3)
            k.star(Y*y+Z*s*11.6,5,1.9,4,gold,1.8)
    # Concave inner arc and convex outer arc share their tips.
    crescent = [(33+25*cos(a),-117+25*sin(a)) for a in
                (pi/3+i*4*pi/54 for i in range(19))]
    crescent += [(45.5-21*sin(i*pi/16),-117-25*sin(pi/3)*cos(i*pi/16)) for i in range(1,16)]
    k.plate(crescent,15,gold)
    k.panel(10,-117,14,16,17,brass)
    k.star(V((40,-117,0)),10,4,5,blue,10)
    k.rod((22,-117,0),(40,-117,0),2,gold)


def abyss(k):
    k.shaft(teal,patina,top=37)
    # A spiral of convex chambers separated by curved golden sutures.
    origin = C-X*8+Y*5
    def polar(t,r,z=0):
        return origin+radial(-.41*pi+tau*1.21*t)*r+Z*z

    def radius(t):
        return 30+49*t**1.42

    for i in range(17):
        t = i/17
        rings = []
        for j in range(5):
            u = t+j/68
            outer = radius(u)
            inner = max(14,outer-39)
            h = 9+7*u+sin(pi*j/4)*2
            rings.append([polar(u+shift,r,h*z) for shift,r,z in [
                (0,outer,0),(.005,outer-2,.63),(.013,outer-9,1),(.020,inner+8,.94),
                (.01,inner,.45),(.01,inner,-.45),(.020,inner+8,-.94),
                (.013,outer-9,-1),(.005,outer-2,-.63)]])
        k.loft(rings,teal if i%3==0 else patina,True)
        k.pipe(rings[0],1.6,gold,True,n=6)
    k.pipe(rings[-1],4,brass,True)
    for s in SIDES:
        k.pipe([polar(t,radius(t)-5,s*(9+7*t)) for t in (j/80 for j in range(81))],
               2.2,gold)
    k.disk(origin,23,30,teal,Z)
    for s in SIDES:
        k.hoop(origin+Z*15*s,21,4,brass)
        k.hoop(origin+Z*16*s,16,2,patina)
        for a in angles(8):
            k.bead(origin+radial(a)*21+Z*19*s,2.2,gold)
    k.oval(origin,(14,14,23),cyan,20,12)
    for s in SIDES:
        k.pipe(bez((0,6,0),(s*12,26,0),(s*34,16,0),(s*37,55,0)),4,brass)
    k.panel(15,-117,21,10,14,brass)
    for s in (-1,0,1):
        end = 45 if s else 55
        y = -117+s*20
        k.pipe(bez((16,-117,0),(24,-117,0),(19,y,0),(end-8,y,0)),4,patina)
        k.plate([(end-13,y-7),(end,y),(end-13,y+7),(end-10,y)],12,gold)


def express(k):
    k.shaft(navy,brass,11,top=38)
    for s in SIDES:
        for i in range(3):
            y,w = 103-16*i,94-i*12
            k.plate([(s*x,h) for x,h in [(20,y+5),(w,y+18),(w-12,y+1),
                     (36,y-13),(20,y-10)]],10,brass,bevel=1.4)
            k.plate([(s*x,h) for x,h in [(31,y+3),(w-6,y+14),(w-13,y+4),
                     (36,y-9)]],12,navy)
            k.rod((s*36,y-9,0),(s*(w-12),y,0),2.2,gold)
    k.hoop(C,49,7,brass)
    k.hoop(C,41,3,navy)
    for a in angles(12):
        k.rod(C,C+radial(a)*44,3.2,gold)
    k.disk(C,26,18,navy,Z)
    for s in SIDES:
        k.hoop(C+Z*s*6,49,1.8,gold)
        k.hoop(C+Y*39+Z*s*10,10,2.5,brass,n=20)
        k.panel(0,B-2,35,43,7,ink,s*12)
        k.stone(C-Y*2+Z*s*16,15,20,9,red,8)
        k.oval(C-Y*2+Z*s*23,(7,11,4),fire,12,7)
        for d in SIDES:
            k.panel(17*d,B-2,4,41,5,gold,s*17)
        k.plate([(-25,101),(25,101),(13,113),(-13,113)],10,brass,s*15)
        k.panel(0,100,49,4,13,gold,s*15)
        k.panel(0,59,45,7,12,gold,s*15)
        k.panel(0,54,32,4,9,brass,s*15)
    for y,w in [(-101,49),(-118,36),(-135,49)]:
        k.plate([(6,y-6),(w-9,y-4),(w-9,y-7),(w,y-7),(w,y+7),
                 (w-9,y+7),(w-9,y+4),(6,y+6)],15,brass)
        k.panel(w-4,y,8,14,18,gold)


def aurora(k):
    k.shaft(violet,gold,12,top=44,flutes=10)
    for i in range(-2,3):
        # Each crystal has a tapered base and a steep, separately cut pavilion.
        base = V((i*17,46+abs(i)*5,0))
        u = radial(pi/2-i*.29)
        v = u.cross(Z)
        h = [108,88,73][abs(i)]
        rings = [[base+u*y+(v*cos(a)+Z*sin(a))*r for a in angles(6)]
                 for y,r in [(0,9),(h*.38,16),(h*.73,15),(h,.8)]]
        k.loft(rings,[mint,violet,jade][abs(i)])
        for j in (1,4,7,10,13,16):
            k.face_finishes[-20+j] = k.materials.index(gold if j in (1,4) else violet)
        k.rod(base,base+u*h*.68,2.5,gold)
    k.plate([(-55,78),(-24,52),(0,61),(24,52),(55,78),(37,39),(0,20),(-37,39)],
            24,brass,bevel=2)
    for s in SIDES:
        for i,m in enumerate([gold,jade,mint,violet,gold]):
            path = [V((x,59+i*5+11*sin(x*.064+i*.25),s*(20-.002*x*x))) for x in range(-60,61,4)]
            k.pipe(path,[.9+2.5*sin(j*pi/30) for j in range(31)],m)
        k.stone(Y*49+Z*s*21,13,19,7,ice,4,mint)
    k.panel(27,-99,45,9,16,gold)
    k.panel(26,-138,42,8,16,gold)
    for x in (9,28,47):
        k.panel(x,-122,6,33,13,brass)
        k.panel(x,-134,9,5,16,gold)
    for x in (9,28):
        k.plate([(x,-118),(x,-100),(x+19,-100),(x+19,-118),
                 (x+14,-111),(x+9.5,-107),(x+5,-111)],15,gold)
        k.stone((x+9.5,-101,0),4,6,10,violet,4)


def works(k):
    k.shaft(ink,brass,14,top=42,flutes=8)
    k.hoop(C,56,8,brass)
    k.disk(C,53,15,ink,Z,36)
    for i,a in enumerate(angles(16)):
        u,v = radial(a),radial(a+pi/2)
        p = [C+u*r+v*w for r,w in [(54,-9),(68,-7),(68,7),(54,9)]]
        k.plate([(q.x,q.y) for q in p],13,brass)
        for s in SIDES:
            k.disk(C+u*56+Z*s*8,3,3,gold,Z,8)
    for x,h in [(-24,153),(18,143)]:
        k.turn(X*x,[(14,89),(10,h-9),(13,h-7),(13,h)],bronze,count=14)
        for y in (h-5,h-21,h-37):
            k.disk(X*x+Y*y,13,6,gold if y==h-5 else red,count=14)
        k.disk(X*x+Y*h,9,1,ink,count=14)
    # Folded paper bird. Alternate the foil on adjacent triangular folds.
    folds = [([(-10,73),(-49,119),(-7,100),(5,79)],cream),
             ([(-10,73),(-49,119),(-22,76)],brass),
             ([(-16,73),(31,120),(15,76),(0,63)],gold),
             ([(0,63),(31,120),(9,79)],cream),
             ([(-5,62),(-47,84),(-14,79),(17,75)],gold),
             ([(6,64),(30,99),(35,94),(18,69)],cream),
             ([(30,99),(49,88),(34,91)],gold)]
    for s in SIDES:
        k.hoop(C+s*Z*8,48,2.4,gold)
        for i,(points,m) in enumerate(folds):
            k.plate(points,4,m,s*(14+i*1.2),.45)
        k.plate([(-22,26),(0,61),(22,26)],10,gold,s*12)
        k.plate([(-16,29),(0,55),(16,29)],5,red,s*17)
        k.panel(0,42,4,11,4,gold,s*20)
        k.bead((0,33,s*21),2,gold)
    k.plate([(5,-94),(54,-94),(54,-105),(39,-105),(39,-112),(48,-112),
             (48,-122),(33,-122),(33,-130),(57,-130),(57,-142),(5,-142)],21,brass,bevel=2)
    for s in SIDES:
        k.panel(22,-118,12,39,4,ink,s*11)
        for y in (-104,-132):
            k.disk((22,y,s*13),4,3,gold,Z,8)
        k.panel(43,-136,23,4,3,gold,s*11)


def tonic(k, fruit):
    juice = finish("Tangerine cordial", "FF8414", .08, .21, .44) if fruit else mint
    shade, light = (fire,lemon) if fruit else (jade,ice)
    shell = finish("Blown opaline glass", "FFEDB6" if fruit else "ADFFEC", .09, .13, .07, .21)
    shell.use_backface_culling = True
    # Separate liquid, meniscus and fluted glass. The bottle has a solid foot
    # and a pinched neck, with a broad flask and a taller, waisted carafe.
    if fruit:
        body = [(46,4),(56,11),(65,24),(76,61),(77,93),(72,138),
                (64,155),(42,175),(32,180),(32,206)]
    else:
        body = [(44,4),(55,11),(62,32),(60,62),(56,92),(62,132),
                (61,153),(54,166),(33,186),(31,206)]
    def flute(a,i,r,h):
        return r+(1.6*cos(a*16) if 1<=i<=7 else 0),h
    k.turn(O,body,shell,count=64,modulation=flute)
    k.turn(O,[(r-4,y+3 if i<2 else y) for i,(r,y) in enumerate(body[:7])]
           + [(body[6][0]-7,158)],juice,count=32)
    k.hoop(Y*155,body[6][0]-5,2.5,light,Y)
    k.turn(O,[(44,0),(50,2),(54,7),(54,11),(49,14)],brass,count=32)
    k.hoop(Y*10,53,2.5,gold,Y)
    for a in angles(12):
        v = X*cos(a)+Z*sin(a)
        k.pipe([v*(r+1)+Y*y for r,y in body[1:4]],2,brass)
        k.bead(v*(body[2][0]+1)+Y*body[2][1],3,gold)
    # Curved enamel sash with rolled gold edges.
    r = 79 if fruit else 62
    k.disk(Y*88,r,34,navy if fruit else teal,count=48)
    for y in (71,105):
        k.hoop(Y*y,r,3.2,gold,Y,48)
    for s in SIDES:
        hub = Y*88+Z*s*r
        if fruit:
            for d in SIDES:
                for i in range(3):
                    def sash(x,y):
                        return Y*y+Z*s*(r+2)*cos(x)+X*d*(r+2)*sin(x)
                    a = .26+i*.31
                    k.pipe([sash(a,75),sash(a+.15,88),sash(a,101)],4.5,gold)
        k.disk(hub,30,11,brass,Z,32)
        k.disk(hub+Z*s*6,26,4,shade,Z,32)
        k.hoop(hub+Z*s*8,26,2.4,gold)
        if fruit:
            k.star(hub+Z*s*10,20,10,8,lemon,4)
            k.bead(hub+Z*s*13,7,cream,.52)
        else:
            k.leaf(hub+Z*s*10-X*13-Y*14,hub+Z*s*10+X*12+Y*17,12,mint,ice)
    for y,w,h,m in [(184,36,6,brass),(192,34,8,shade),(199,40,6,gold),
                    (211,41,19,brass),(223,39,6,gold),(227,33,4,shade),(231,14,7,brass)]:
        k.disk(Y*y,w,h,m,count=32)
    for a in angles(20):
        v = X*cos(a)+Z*sin(a)
        k.pipe([v*40+Y*y for y in (201,204,216,220)],[2,4.6,4.6,2],gold,n=7)
    if fruit:
        path = [Y*y for y in range(230,271,5)]
        path.extend(bez(path[-1],(0,296,0),(-33,294,0),(-66,315,0),16)[1:])
    else:
        path = bez((0,230,0),(1,288,0),(-65,260,0),(-47,237,0))
        path += bez(path[-1],(-26,212,0),(19,284,0),(-42,314,0))[1:]
    k.pipe(path,7.5,cream if fruit else mint,n=12)
    for i in range(1,len(path)-1,2 if fruit else 6):
        k.pipe([path[i].lerp(path[i-1],.2),path[i],path[i].lerp(path[i+1],.8)],
               7.85,red if fruit else gold,n=12)
    end = (path[-1]-path[-2]).normalized()
    k.disk(path[-1],7.7,2,gold,end,16)
    k.disk(path[-1]+end,5,1,ink,end,16)
    if fruit:
        p = V((53,217,16))
        k.disk(p,44,15,juice,Z,40)
        for s in SIDES:
            k.disk(p+Z*s*8,39,3,cream,Z,40)
            k.hoop(p+Z*s*8,42,2.6,lemon)
            for i,a in enumerate(angles(9)):
                pts = [p+radial(a)*5]+[p+radial(a+t)*35 for t in (-.30,-.15,0,.15,.30)]
                k.plate([(v.x,v.y) for v in pts],3,fire if i%3 else juice,p.z+s*10,.5)
                if i%3==1:
                    k.leaf(p+radial(a)*12+s*Z*12,p+radial(a)*20+s*Z*12,2,cream,None)
        k.leaf((35,233,0),(80,280,0),16,jade,mint)
    else:
        k.pipe(bez((23,203,15),(54,235,24),(42,247,20),(52,274,12)),3.5,gold)
        for a,b,w,m in [((42,233,20),(99,252,10),18,jade),
                        ((45,244,20),(21,291,16),15,mint),
                        ((48,255,16),(76,302,11),17,jade)]:
            k.leaf(a,b,w,m,ice)
            a,b = V(a),V(b)
            for t in (.31,.51):
                for s in SIDES:
                    v = (b-a).cross(Z).normalized()
                    k.rod(a.lerp(b,t)+Z*w*.38,a.lerp(b,t+.18)+v*w*.70*s+Z*w*.10,1,mint,.5,5)


MODELS = {
    "key_101": garden, "key_102": liner, "key_103": synth, "key_104": forge,
    "key_107": orrery, "key_105": abyss, "key_108": express, "key_109": aurora,
    "key_106": works, "winter_juice_leaf": lambda k: tonic(k, False),
    "winter_juice_fruit": lambda k: tonic(k, True),
}


def export(name):
    key = name.startswith("key_")
    k = Jewel()
    MODELS[name](k)
    low, high = [V(list(map(f,zip(*k.vertices)))) for f in (min,max)]
    pivot = (low+high)*.5 if key else Y*low.y
    k.vertices = [(V(v)-pivot)*.001 for v in k.vertices]
    bpy.ops.object.select_all(action="DESELECT")
    obj = k.build(name)
    bpy.context.view_layer.objects.active = obj
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm, faces=list(bm.faces),ngon_method='EAR_CLIP')
    assert all(e.is_manifold for e in bm.edges), name
    assert all(f.calc_area()>1e-13 for f in bm.faces), name
    for e in bm.edges:
        if e.calc_face_angle() > radians(46):
            e.smooth = False
    count = len(bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    # Materials are solid PBR. Pack a UV map for importers generating tangents.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=radians(60),island_margin=.001,scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    # Test the same UV derivatives an importer needs for a tangent frame.
    uv = np.empty(len(mesh.loops)*2, dtype=np.float32)
    mesh.uv_layers.active.uv.foreach_get("vector",uv)
    a,b,c = uv.reshape(-1,3,2).astype(np.float64).transpose(1,0,2)
    areas = np.linalg.det(np.stack((b-a,c-a),axis=1))
    assert np.all(np.abs(areas)>1e-13), f"{name} has a collapsed UV triangle"
    mesh.calc_tangents()
    tangents = np.empty(len(mesh.loops)*3, dtype=np.float32)
    mesh.loops.foreach_get("tangent",tangents)
    lengths = np.linalg.norm(tangents.reshape(-1,3),axis=1)
    assert np.all(np.abs(lengths-1)<.001), f"{name} has an invalid tangent frame"
    mesh.free_tangents()
    path = OUT / ("keys" if key else "rebuild") / (name+".glb")
    path.parent.mkdir(exist_ok=True)
    status = bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_yup=True, use_selection=True,
        export_materials="EXPORT", export_normals=True, export_texcoords=True,
        export_tangents=False, export_vertex_color="NONE", export_animations=False,
        export_cameras=False, export_lights=False)
    raw = path.read_bytes()
    magic,version,length,size,kind = struct.unpack_from("<4sIIII",raw)
    assert status=={"FINISHED"} and (magic,version,length,kind)==(b"glTF",2,len(raw),0x4E4F534A)
    gltf = json.loads(raw[20:20+size])
    assert len(gltf["meshes"])==len(gltf["nodes"])==1
    prims = gltf["meshes"][0]["primitives"]
    acc = gltf["accessors"]
    assert all({"POSITION","NORMAL","TEXCOORD_0"} <= p["attributes"].keys() for p in prims)
    assert sum(acc[p["indices"]]["count"] for p in prims) == count*3
    bounds = [acc[p["attributes"]["POSITION"]] for p in prims]
    lo = V([min(a["min"][j] for a in bounds) for j in range(3)])
    hi = V([max(a["max"][j] for a in bounds) for j in range(3)])
    if key:
        assert (lo+hi).length < 1e-6 and .24 <= hi.y-lo.y <= .32
    else:
        assert abs(lo.y) < 1e-6 and .28 <= hi.y-lo.y <= .34
    print(f"VERIFIED {name} {length:,} bytes {count:,} triangles {len(prims)} surfaces "
          f"{tuple(round(v*1000,2) for v in hi-lo)} mm",flush=True)
    bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.meshes.remove(mesh)


if __name__ == "__main__":
    for stem in (sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else MODELS):
        export(stem)
