"""CURTAIN CALL  /  Collection 06
Original editable party vacuum, authored in Blender 5.3 with the chosen Rift Tear EX / Long Echo cues.
Supply the output folder after -- with an audio/ subdirectory and cues.json.
Design dimensions below use millimetres in Godot orientation. The scene and GLB use metres.
The code is also embedded in the .blend as a plain text resource.
"""
from __future__ import annotations
import json
import struct
import random
import sys
import hashlib
import wave
from pathlib import Path
from functools import lru_cache
from math import sin, cos, pi, tau, radians, sqrt, copysign, floor, exp, atan2
from collections import defaultdict
import bpy
from mathutils import Vector as V, Quaternion as Q, Matrix

OUT = Path(sys.argv[sys.argv.index("--")+1]).resolve() if "--" in sys.argv else Path(__file__).resolve().parent
BLEND = OUT / "Curtain Call.blend"
GLB = OUT / "curtain-call.glb"
FPS = 60
SEED = 6061506
rng = random.Random(SEED)
O, X, Y, Z = map(V, [(0,0,0),(1,0,0),(0,1,0),(0,0,1)])
TAKE = {"Idle":120, "Burst":30, "Charge":60, "Finale":72, "Recover":36, "Reload":84}
CUES = {"Burst":3, "Finale":6}
# For the overview, reuse the exact same actions. The holding pose is shared
# by the end of Charge and frame zero of both Finale and Recover.
MUSIC = json.loads((OUT/"cues.json").read_text(encoding="utf-8"))
SHOW = [(0,"Idle",None)]
for item in MUSIC["reel"]:
    key = item["key"]
    SHOW.append((132 + item["at"], MUSIC["cues"][key]["action"], key))
START = {name:min(f for f,clip,track in SHOW if name==clip) for name in TAKE}
BEAT = MUSIC["cues"]["reload"]["markers"]
FOLDS = BEAT["folds"]
SEAL = BEAT["seal"]
FIRST = FOLDS[0]
GRIP = V((75,652.5,129.5))
SUPPORT = V((-88,40,-80))
CASK = V((0,355,-68))
NECK = V((0,355,-304))
PITCH = radians(4.8)
F = V((0,sin(PITCH),-cos(PITCH)))             # outward along the flower
H = V((0,cos(PITCH),sin(PITCH)))
BASE = NECK + F*245
PORTAL = BASE + F*208
EXIT = BASE + F*249
SEAT = V((-47,516,18))
HINGE = SEAT-Z*97
WIND = V((-70,543,18))
PAPER = ['FF3180','24E4E8','FFCA32','FF5844','A289FF','FF58DB','37EDB4',
         '19BCF7','FFAF14','FB3672','FFE866','35CFE0','FF78B2']
# Satin, dark grape lacquer and a gold palette from deep reflection to a sunlit edge.
INK, VELVET, GRAPE, LILAC = '120F20','211A30','3C304A','655378'
DEEP, BRONZE, HONEY, GOLD, SUN, CREAM = '572309','AA4809','E7850D','FFB72C','FFDC77','FFE7BB'
RED, ROSE, WINE = 'EB1234','FF4760','7B071E'
TURQ, AQUA, ICE = '047E99','0AE7F6','BCFFFF'
MID, LUX, THISTLE = '6925FB','D571FF','FFF3FF'
BRASS = 'Brass'
LAC = 'Lacquer'
SAT = 'Enamel'
RUB = 'Rubber'
PAP = 'Paper'
GEM = 'Prism'
GLS = 'Glass'
EM_T = 'Seafoam'
EM_V = 'Ultraviolet'
EM_G = 'Limelight'
EM_C = 'Starlight'
EM_P = 'Fuchsia'
EM_S = 'Corona'
# Materials use a shared linear, per-vertex livery. No files, world probes or drivers.
# key : (name, metal, roughness, constant emission sRGB, strength, alpha, two sided)
SURFACES = {
    BRASS: ('01 | Marigold / polished brass',.69,.243,None,0,1,False),
    LAC:   ('02 | Midnight plum / coach lacquer',.32,.265,None,0,1,False),
    SAT:   ('03 | Porcelain / silk',.11,.333,None,0,1,False),
    RUB:   ('04 | Tyre rubber / recesses',.028,.547,None,0,1,False),
    PAP:   ('05 | Die-cut festival paper',.025,.545,'FFC9B2',.024,1,True),
    GEM:   ('06 | Aurora / cut glass',.22,.158,'5352FF',.135,1,False),
    GLS:   ('07 | Gumball glass / single shell',.08,.153,None,0,.162,False),
    EM_T:  ('08 | Turquoise / fan thread',.09,.245,'0EECFF',2.1,1,True),
    EM_V:  ('09 | Violet / rear tubing',.06,.235,'AF16FF',2.6,1,True),
    EM_G:  ('10 | Marquee / amber',.09,.24,'FF8812',2.3,1,True),
    EM_C:  ('11 | Moonlit glints',.08,.22,'BCEDFF',1.35,1,True),
    EM_P:  ('12 | Sugar pink / orrery',.06,.24,'FF41E3',1.97,1,True),
    EM_S:  ('13 | Eclipse / amethyst',.07,.265,'6410FF',.55,1,True),
}
@lru_cache(None)
def rgb(hexcode):
    def lin(c):
        a=c/255
        return a/12.92 if a<=.04045 else ((a+.055)/1.055)**2.4
    return tuple(lin(n) for n in bytes.fromhex(hexcode))
def col(c):
    return rgb(c) if isinstance(c,str) else c
def tint(c,k):
    return tuple(max(0,min(1,x*k)) for x in col(c))
def mix(a,b,t):
    return tuple(x*(1-t)+y*t for x,y in zip(col(a),col(b)))
def clamp(v,a=0,b=1):
    return min(b,max(a,v))
def ease(t):
    t=clamp(t)
    return t*t*(3-2*t)
def bellcurve(t,c,width):
    return exp(-((t-c)/width)**2)
def point(v):
    return V((v[0]*.001,-v[2]*.001,v[1]*.001))
def axis(v):
    return V((v[0],-v[2],v[1]))
def orient(v,a):
    return Q(axis(v.normalized()),a)
def degrees(v,a):
    return orient(v,radians(a))
def ortho(n,u=None):
    n=V(n).normalized()
    if u is None:
        u = Y if abs(n.dot(Y))<.96 else X
    u=(u-n*n.dot(u)).normalized()
    return u,n.cross(u)
def polar(u,v,a):
    return u*cos(a)+v*sin(a)
def radial(a):
    return H*cos(a)+X*sin(a)
def tangent(a):
    return X*cos(a)-H*sin(a)
def angles(n,offset=0):
    return [offset+i*tau/n for i in range(n)]
def spline(p,t):
    q=list(map(V,p))
    while len(q)>1:
        q=[a.lerp(b,t) for a,b in zip(q,q[1:])]
    return q[0]
def bez(ctrl,n):
    return [spline(ctrl,i/n) for i in range(n+1)]
def val(param,i):
    return param[i] if isinstance(param,list) else param
def on(v):
    return v if isinstance(v,V) else V(v)

# Rigid vertex assignments keep the moving pieces independently editable.
BONES = {}
def joint(name,p,parent='Carriage',group='Cabinet',size=22):
    BONES[name]=(V(p),parent,group,size)
    return name
joint('Carriage',GRIP,None,'Cabinet',68)
joint('Bell',BASE,'Carriage','Flower',68)
joint('Bloom',BASE,'Bell','Flower',53)
joint('Eclipse',PORTAL,'Bell','Flower',30)
joint('Breath',PORTAL,'Eclipse','Flower',35)
joint('Hatch',HINGE,'Carriage','Cabinet',43)
joint('Key',WIND,'Hatch','Cabinet',48)
joint('Gather',CASK,'Carriage','Hopper',35)
joint('Marquee',V((0,181,347)),'Carriage','Cabinet',16)
PARTS=[]
class Part:
    """Edit-friendly mesh assembly. The GLB re-batches the exact same data by finish."""
    def __init__(self,name,chapter='01 | Carriage',batch='Cabinet',bone='Carriage',register=True):
        self.name=name
        self.chapter=chapter
        self.batch=batch
        self.bone=bone
        self.vert=[]
        self.coat=[]
        self.groups=defaultdict(list)
        self.bends=[]
        self.faces=[]
        self.mats=[]
        self.soft=[]
        if register: PARTS.append(self)
    def v(self,p,c):
        i=len(self.vert)
        self.vert.append(point(p))
        self.coat.append(col(c))
        self.groups[self.bone].append(i)
        return i
    def poly(self,idx,mat,smooth=False,flip=False):
        self.faces.append(tuple(reversed(idx)) if flip else tuple(idx))
        self.mats.append(mat)
        self.soft.append(smooth)
    def flat(self,pts,c,mat,flip=False):
        self.poly([self.v(p,val(c,i)) for i,p in enumerate(pts)],mat,False,flip)
    def stitch(self,a,b,mat,smooth=True,wrap=True,flip=False):
        for i in range(len(a) if wrap else len(a)-1):
            j=(i+1)%len(a)
            self.poly((a[i],a[j],b[j],b[i]),val(mat,i),smooth,flip)
    def cap(self,ring,mat,flip=False):
        self.poly(ring,mat,False,flip)
    def absorb(self,other):
        k=len(self.vert)
        self.vert.extend(other.vert)
        self.coat.extend(other.coat)
        for bone,ids in other.groups.items():
            self.groups[bone].extend(i+k for i in ids)
        self.bends.extend(([i+k for i in idx],a,b,w) for idx,a,b,w in other.bends)
        self.faces.extend(tuple(i+k for i in f) for f in other.faces)
        self.soft.extend(other.soft)
        self.mats.extend(other.mats)
    def make(self,parent,collection):
        me=bpy.data.meshes.new(self.name)
        me.from_pydata(self.vert,[],self.faces)
        keys=list(dict.fromkeys(self.mats))
        for k in keys:
            me.materials.append(MAT[k])
        mi={k:i for i,k in enumerate(keys)}
        me.polygons.foreach_set("material_index",[mi[s] for s in self.mats])
        me.polygons.foreach_set("use_smooth",self.soft)
        attr=me.color_attributes.new(name='Livery',type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set('color',[v for c in self.coat for v in (*c,1.0)])
        me.color_attributes.active_color=attr
        me.update()
        ob=bpy.data.objects.new(self.name,me)
        collection.objects.link(ob)
        ob.parent=parent
        def vg(bone):
            return ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
        for bone,ids in self.groups.items():
            if bone!='Bloom':
                vg(bone).add(ids,1,'REPLACE')
                continue
            # Leave the collar seated, while the rest of each brass leaf flexes
            # along its meridian. Use the same envelope for piping and ornament.
            weights=defaultdict(list)
            for i in ids:
                station=(self.vert[i]-point(BASE)).dot(axis(F))*1000
                weights[round(64*ease((station-16)/161))].append(i)
            arm,lip=vg('Bell'),vg('Bloom')
            for k,indices in weights.items():
                if k<64: arm.add(indices,1-k/64,'REPLACE')
                if k>0: lip.add(indices,k/64,'REPLACE')
        for idx,a,b,w in self.bends:
            vg(a).add(idx,1-w,'REPLACE')
            vg(b).add(idx,w,'REPLACE')
        md=ob.modifiers.new('Stage mechanics','ARMATURE')
        md.object=parent
        md.use_vertex_groups=True
        return ob

def lathe(m,o,n,rows,mat=BRASS,seg=32,closed=False,caps=False,u=None,smooth=True,shade=0):
    """Each row is radius, axial station, dye [, finish for following interval]."""
    o,n=V(o),V(n).normalized()
    u,v=ortho(n,u)
    unit=[polar(u,v,a) for a in angles(seg)]
    rings=[]
    for r,h,c,*_ in rows:
        ring=[]
        for d in unit:
            color=tint(c,1+shade*d.dot(Y)) if shade else c
            ring.append(m.v(o+n*h+d*r,color))
        rings.append(ring)
    for i in range(len(rows) if closed else len(rows)-1):
        m.stitch(rings[i],rings[(i+1)%len(rows)],rows[i][3] if len(rows[i])>3 else mat,smooth)
    if caps:
        m.cap(rings[0],mat,True)
        m.cap(rings[-1],mat)
    return rings

def disc(m,o,n,r,d,c,mat=BRASS,seg=24,bevel=0):
    h=d*.5
    if r<=8: seg=min(seg,8)
    elif r<=27: seg=min(seg,16)
    b=min(bevel,h*.91,r*.63)
    profile=[(r,-h,c),(r,h,c)]
    if b:
        profile=[(r-b,-h,tint(c,.57)),(r,b-h,tint(c,.79)),(r,h-b,c),(r-b,h,tint(c,1.16))]
    return lathe(m,o,n,profile,mat,seg,caps=True)
def torus(m,o,n,r,w,c,mat=BRASS,seg=32,sides=6):
    if w<2: sides=min(sides,4)
    elif w<4: sides=min(sides,5)
    if r<=16: seg=min(seg,12)
    elif r<=34: seg=min(seg,18)
    elif r<=59: seg=min(seg,24)
    return lathe(m,o,n,[(r+w*cos(a),w*sin(a),tint(c,.88+.12*sin(a))) for a in angles(sides)],
                 mat,seg,closed=True,shade=.14)
def dome(m,o,n,r,depth,c,mat=BRASS,seg=12,steps=3,u=None,r2=None,base=True):
    """Seated ellipsoidal cabochon, normal along n."""
    n=V(n).normalized()
    u,v=ortho(n,u)
    if r<=3.8: seg,steps=min(seg,6),1
    elif r<=7.: seg,steps=min(seg,8),min(steps,2)
    elif r<=14: seg,steps=min(seg,12),min(steps,3)
    r2=r if r2 is None else r2
    ring=None
    for i in range(steps):
        a=i*pi/(2*steps)
        nxt=[m.v(o+n*(depth*sin(a))+(u*(cos(t)*r)+v*(sin(t)*r2))*cos(a),
                 tint(c,.70+.30*sin(a)+.17*sin(t))) for t in angles(seg)]
        if ring is not None: m.stitch(ring,nxt,mat)
        elif base: m.cap(nxt,mat,True)
        ring=nxt
    pole=m.v(o+n*depth,tint(c,1.10))
    for i in range(seg):
        m.poly((ring[i],ring[(i+1)%seg],pole),mat,True)

def tube(m,pts,r,c,mat=BRASS,sides=7,u=None,closed=False,caps=True,minor=None,smooth=True):
    """Parallel-transported swept section, optionally elliptical and variable."""
    pts=list(map(V,pts))
    radius=max(r) if isinstance(r,list) else r
    if radius<1.95:
        sides=min(sides,3 if mat in (EM_T,EM_P,EM_G,EM_C,EM_S) else 4)
    elif radius<=3.6:
        sides=min(sides,4 if mat==BRASS else 5)
    elif radius<=6.5: sides=min(sides,6)
    # Keep both ends seated. Short runs of trim have a low-section sweep.
    rows=[]
    ref=u
    for i,p in enumerate(pts):
        a=pts[i-1] if closed or i else p
        b=pts[(i+1)%len(pts)] if closed or i<len(pts)-1 else p
        t=(b-a).normalized()
        if ref is not None and abs(t.dot(ref))>.987: ref=None
        wide,deep=ortho(t,ref)
        ref=wide
        rr=val(r,i)
        ss=rr if minor is None else val(minor,i)
        rows.append([m.v(p+wide*(cos(q)*rr)+deep*(sin(q)*ss),val(c,i)) for q in angles(sides)])
    for i in range(len(pts) if closed else len(pts)-1):
        m.stitch(rows[i],rows[(i+1)%len(pts)],mat,smooth)
    if not closed and caps:
        m.cap(rows[0],mat,True)
        m.cap(rows[-1],mat)
    return rows

def chasing(m,pts,normals,width,dye,mat=BRASS,closed=False,bury=1.1):
    """Two sloping planes chased into a curved support. No hidden underside."""
    rows=[]
    for i,p in enumerate(pts):
        a=pts[i-1] if closed or i else p
        b=pts[(i+1)%len(pts)] if closed or i<len(pts)-1 else p
        n=val(normals,i).normalized()
        cross=(b-a).cross(n).normalized()
        w=val(width,i)
        c=val(dye,i)
        rows.append([m.v(p-n*bury-cross*w,tint(c,.48)),
                     m.v(p+n*w*.83,tint(c,1.24)),
                     m.v(p-n*bury+cross*w,tint(c,.76))])
    for i in range(len(pts) if closed else len(pts)-1):
        m.stitch(rows[i],rows[(i+1)%len(pts)],mat,False,False)
def arc(m,o,n,r,a,b,w,c,mat,steps=14,sides=6,u=None):
    u,v=ortho(n,u)
    tube(m,[o+polar(u,v,a+(b-a)*i/steps)*r for i in range(steps+1)],w,c,mat,sides,n)
def stud(m,p,n,r=4.4,mat=BRASS,c=GOLD):
    dome(m,p,n,r,r*.77,c,mat,8,2,base=False)
def rivets(m,o,n,r,num,size,c=HONEY,phase=0):
    u,v=ortho(n)
    for a in angles(num,phase):
        stud(m,o+r*polar(u,v,a),n,size,BRASS,c)
def band(m,o,n,r,d,metal=GOLD,seg=32,studs=0,lip=2.3):
    h=d*.5
    lip=min(h*.42,lip)
    lathe(m,o,n,[(r-5,-h,DEEP),(r-lip,-h,metal),(r,-h+lip,SUN),
                 (r,h-lip,metal),(r-lip,h,SUN),(r-5,h,BRONZE)],BRASS,seg,closed=True,shade=.20)
    if studs:
        u,v=ortho(n)
        for a in angles(studs,pi/studs):
            d0=polar(u,v,a)
            stud(m,o+d0*(r-.6),d0,min(d*.23,5.5),BRASS,HONEY)
def spow(t,p):
    return copysign(abs(t)**p,t)
def rounded_loop(c,u,v,rx,ry,power=3.4,n=24):
    return [c+u*(rx*spow(cos(a),2/power))+v*(ry*spow(sin(a),2/power)) for a in angles(n)]
def plaque(m,c,u,v,rx,ry,d,c0,mat=LAC,edge=3,power=3.4,n=24):
    """Soft rounded panel extruded along u cross v. c is the centre of its back."""
    normal=u.cross(v).normalized()
    if min(rx,ry)<23: n=min(n,14)
    elif min(rx,ry)<45: n=min(n,18)
    e=min(edge,d*.49,rx*.5,ry*.5)
    rows=[]
    for h,bevel,colr in [(0,e,tint(c0,.56)),(e,0,tint(c0,.78)),(d-e,0,c0),(d,e,tint(c0,1.16))]:
        rows.append([m.v(p,colr) for p in rounded_loop(c+normal*h,u,v,rx-bevel,ry-bevel,power,n)])
    for a,b in zip(rows,rows[1:]): m.stitch(a,b,mat)
    m.cap(rows[0],mat,True)
    m.cap(rows[-1],mat)
def lozenge(m,c,u,v,ru,rv,depth,c0,mat=BRASS,flip=False):
    n=u.cross(v).normalized()
    ids=[m.v(c+d,colr) for d,colr in [(u*ru,tint(c0,.64)),(v*rv,tint(c0,1.3)),
          (-u*ru,c0),(-v*rv,tint(c0,.75))]]
    mid=m.v(c+n*depth,tint(c0,1.22))
    for i in range(4): m.poly((ids[i],ids[(i+1)%4],mid),mat,False,flip)
def glint(m,c,u,v,r,colr=THISTLE,mat=EM_C):
    # Concave, four-point light reflection with a ridged centre.
    n=u.cross(v).normalized()
    tip=m.v(c+n*r*.19,colr)
    rim=[m.v(c+(u*(.7*cos(a))+v*sin(a))*r*(.23 if i%2 else 1),
             tint(colr,.63 if i%2 else 1)) for i,a in enumerate(angles(8))]
    for i in range(8): m.poly((rim[i],rim[(i+1)%8],tip),mat)


# ——— Coachwork ———————————————————————————————————————————————————————————
def carriage():
    m=Part('01.1 | Coach • deep plum monocoque')
    # Nose, belly and rear kick-up. Shoulder narrows between the two rear tyres.
    stations=[(-391,84,130,286),(-385,111,111,305),(-361,140,100,322),
              (-314,155,96,305),(-272,162,82,285),(-230,165,57,278),
              (-190,166,47,279),(-145,166,45,279),(-74,166,45,279),
              (35,166,45,279),(108,165,47,281),(155,156,56,286),
              (184,131,72,288),(211,118,79,297),(264,118,79,300),
              (302,118,82,299),(330,114,94,292),(343,104,108,280)]
    rings=[]
    for z,r,lo,hi in stations:
        ring=[]
        for a in angles(24):
            p=V((r*spow(cos(a),.425),.5*(lo+hi+(hi-lo)*spow(sin(a),.425)),z))
            dye=mix(INK,GRAPE,.18+.42*max(0,sin(a))+.29*max(0,cos(4*a)))
            ring.append(m.v(p,dye))
        rings.append(ring)
    for a,b in zip(rings,rings[1:]): m.stitch(a,b,LAC)
    m.cap(rings[0],LAC,True)
    m.cap(rings[-1],LAC)
    # A shallow finger rest runs across the belly, proud of the smooth porcelain.
    plaque(m,V((0,50,-80)),X,Z,142,58,10,VELVET,RUB,4,3.5,24)
    for i in range(-2,3):
        tube(m,[V((-129,41,-80+i*18)),V((129,41,-80+i*18))],1.82,GRAPE,RUB,5)
    m=Part('01.2 | Coach • ivory running boards and rolled piping')
    # The rail bends around the shoulder. Front and back trim return onto the hull.
    for s in (-1,1):
        side=X*s
        base=[(104,123,-386),(135,111,-367),(151,108,-335),(159,107,-305),
              (164,104,-285),(168,95,-263),(171,77,-244),(172,59,-218),
              (172,46,-188),(172,39,-163),(172,38,-137),(172,40,-98),
              (172,45,-66),(172,52,-39),(172,54,-33),(172,51,-22),
              (172,42,7),(172,38,40),(172,38,75),(172,43,106),
              (171,56,137),(169,76,163),(165,97,179),(161,121,193),
              (160,143,208),(157,161,230),(154,171,254),
              (151,174,279),(144,175,302),(130,175,328),(117,171,336)]
        path=[V((x*s,y,z)) for x,y,z in base]
        tube(m,path,12.5,[mix('B46532',CREAM,.54+.39*sin(i*.7)**2) for i in range(len(path))],
             SAT,10,X,minor=11)
        tube(m,[p+Y*9+side*6 for p in path],3.2,GOLD,BRASS,6,X)
        tube(m,[p-Y*8.5+side*5 for p in path],2.5,HONEY,BRASS,6,X)
        # Sinuous upper coaming sits just above the two fan lunettes.
        crown=[(115,238,-388),(140,228,-370),(152,219,-342),(159,218,-312),
               (167,221,-285),(171,233,-263),(175,256,-232),(176,272,-207),
               (178,282,-181),(178,286,-150),(178,286,73),(177,282,106),
               (174,269,140),(171,247,164),(168,214,185),(167,197,199)]
        p=[V((x*s,y,z)) for x,y,z in crown]
        tube(m,p,12,VELVET,LAC,10,X,minor=10)
        tube(m,[q+Y*5+side*9 for q in p],4.15,GOLD,BRASS,7,X)
        tube(m,[q-Y*6+side*9.5 for q in p],2.65,HONEY,BRASS,6,X)
        # Red carpet flourish on the join between the fans.
        z=-37
        for y in (69,237):
            lozenge(m,V((s*175,y,z)),-s*Z,Y,9,12,5,GOLD)
        # Raised cheeks on each shoulder with two amber inlaid slits.
        n=V((s*.974,0,-.225)).normalized()
        u=Y.cross(n)
        a=V((s*150,162,-319))
        plaque(m,a,u,Y,52,48,13,'251B29',LAC,6,3.5,20)
        for y in (-14,14):
            b=a+Y*y+n*11
            plaque(m,b,u,Y,39,9.7,5,HONEY,BRASS,1.9,3.1,16)
            tube(m,[b+n*5.5-u*30,b+n*5.5+u*30],5,CREAM,EM_G,8)
            for w in (-1,1): stud(m,b+n*5.5+u*(30*w),u*w,5,EM_G,CREAM)
        # Inlaid miniature corner studs on the dark cheek.
        for y in (-31,31): stud(m,a+Y*y+n*13,n,3.3)
    tube(m,[V((x,123,-386-8*cos(x*pi/212))) for x in (-105,-84,-53,0,53,84,105)],
         11,CREAM,SAT,9,Y)
    tube(m,[V((x,132,-387-9*cos(x*pi/212))) for x in (-105,-84,-53,0,53,84,105)],
         3,GOLD,BRASS,6,Y)
    plaque(m,V((0,184,-387)),-X,Y,85,37,13,INK,LAC,4,3.7)
    for i in range(-4,5):
        a=V((i*15,181,-401))
        tube(m,[a-Y*16,a+Y*16],3.1,GRAPE,LAC,6)
    for s in (-1,1):
        stud(m,V((s*75,183,-399)),-Z,4.5)

def wheels():
    for s in (-1,1):
        n=s*X
        m=Part(('01.3 | Port' if s<0 else '01.4 | Starboard')+' • touring wheel and caster')
        c=V((174*s,76,267))
        disc(m,V((s*118,76,267)),n,29,55,VELVET,LAC,16,4)
        # Fine grooves between two tread tracks, crowned shoulders and a black sidewall.
        rows=[(41,-35,INK),(53,-39,'30263B'),(64,-36,'251F30'),(72,-28,'171223'),
              (75,-21,'282032'),(75,-4,'26202E'),(73,-2,'0D0A14'),(73,2,'0D0A14'),
              (75,4,'282033'),(75,21,'2B2337'),(72,29,'332B40'),(65,36,'2C2238'),
              (59,38,'21192B'),(54,38.4,'382D43'),(50,38,'251D30'),(42,37,INK)]
        lathe(m,c,n,rows,RUB,28,closed=True)
        u,v=ortho(n)
        for i,a in enumerate(angles(30)):
            for sign in (-1,1):
                # Chevron tread blocks with rolled shoulders instead of an engraved texture.
                p=[]
                for h,off,r in ((3,.035,75.7),(21,-.007,76),(28,-.034,73)):
                    p.append([m.v(c+polar(u,v,a+off+d)*r+n*h*sign,
                             '30283B' if i%2 else '282031') for d in (-.077,.077)])
                for x,y in zip(p,p[1:]):
                    m.stitch(x,y,RUB,True,False,sign<0)
        torus(m,c+n*38,n,53,1.6,'45384E',RUB,24,5)
        lathe(m,c,n,[(12,-36,DEEP),(41,-36,BRONZE),(44,-31,HONEY),(44,36,BRONZE),
              (42,40,GOLD),(37,41,SUN),(35,38,HONEY),(30,33,BRONZE),
              (23,32,HONEY),(17,35,GOLD),(12,38,SUN)],BRASS,28,caps=True,shade=.18)
        dome(m,c+n*35,n,22,15,GOLD,BRASS,16,4)
        torus(m,c+n*36,n,22,2.2,BRONZE,BRASS,20,5)
        rivets(m,c+n*34,n,30,6,2.2,GOLD)
        # Small split front caster set into the integral fork.
        c=V((100*s,43,-312))
        disc(m,c,n,22,71,HONEY,BRASS,16,3)
        for side in (-1,1):
            h=c+n*side*16
            lathe(m,h,n,[(20,-12,INK),(33,-12,VELVET),(41,-8,'342C3F'),(43,-4,'241E30'),
                  (43,5,'30273A'),(41,9,'22192E'),(36,12,'3C3145'),(20,12,INK)],RUB,22,closed=True)
        torus(m,c+n*31,n,20,3,BRONZE,BRASS,16,5)
        dome(m,c+n*33,n,15,10,GOLD,BRASS,12,3)
        plaque(m,V((s*97,85,-312)),-s*Z,Y,21,31,6,GRAPE,LAC,2,3.2,16)
        disc(m,V((s*100,95,-312)),Y,29,12,HONEY,BRASS,16,2.1)

def fans():
    # The paired housings on BOTH sides share the same sense of depth. Each blade
    # has a rolled leading lip, a hollow back and a bowed, pitched airfoil section.
    for s in (-1,1):
        n=s*X
        u,v=Y,n.cross(Y)
        side='Port' if s<0 else 'Starboard'
        m=Part('02 | '+side+' • spectacle rims','02 | Turbines')
        for i,z in enumerate((-145,71)):
            c=V((s*166,156,z))
            # Continuous turned housing, including the recessed luminous gasket.
            lathe(m,c,n,[(101,-18,VELVET),(107,-7,'38263B'),(107,11,DEEP,BRASS),
                  (108,14,GOLD,BRASS),(108,19,HONEY,BRASS),(106,21,SUN,BRASS),
                  (106,32,HONEY,BRASS),(105,38,GOLD,BRASS),(102.5,41,SUN,BRASS),
                  (94,41,GOLD,BRASS),(91,39,SUN,BRASS),(89,37,BRONZE,EM_T),
                  (87.8,35.4,'88FFFF',EM_T),(87.8,32.8,'11DCE6'),(89,18,'053849')],
                  LAC,36,caps=True,shade=.19)
            rivets(m,c+n*40.6,n,98,10,2.6,BRONZE,pi/10)
            for a in angles(10):
                d=polar(u,v,a)
                stud(m,c+n*41+d*97,n,2.05,BRASS,SUN)
            name='Fan_'+('L' if s<0 else 'R')+str(i+1)
            joint(name,c+n*26,'Carriage','Turbines',26)
            rotor=Part('02 | '+side+' • '+('lead' if i==0 else 'echo')+' impeller',
                       '02 | Turbines','Cabinet',name)
            for blade,a0 in enumerate(angles(7,i*pi/7)):
                # A subtle cue on the first blade makes the spin readable at speed.
                left=[]
                rows=[]
                for k in range(8):
                    t=k/7
                    r=16+70*t
                    a=a0+.88*t+.19*sin(pi*t)
                    line=[]
                    for j,f in enumerate((0,.12,.43,.76,1)):
                        w=.71+.096*sin(t*pi)-.055*t
                        d=polar(u,v,a+f*w)
                        h=34-10*f+5.0*sin(f*pi)*sin(t*pi)+1.7*cos(t*pi)
                        dye=['57FFFF','12C8D8','0A6279','12374E','061B2C'][j]
                        if blade==0 and j in (1,2): dye=mix(dye,ICE,.11)
                        p=c+r*d+n*h
                        if j==0: left.append(p)
                        line.append(rotor.v(p,dye))
                    rows.append(line)
                # Across is angular, next row is radial. Reverse to face outward.
                for row,nxt in zip(rows,rows[1:]):
                    rotor.stitch(row,nxt,LAC,True,False,True)
                tube(rotor,left,[.85,1.4,1.66,1.8,1.72,1.46,1.24,.76],ICE,EM_T,5,n)
                trailing=[rotor.vert[q[-1]] for q in rows]
                # Small folded trailing edge into the dark recess.
                inner=[]
                for k,p in enumerate(trailing):
                    inner.append(rotor.v(V((p.x,p.z,-p.y))*1000-n*4,INK))
                rotor.stitch([q[-1] for q in rows],inner,LAC,True,False)
            disc(m,c+n*30,n,24,22,TURQ,LAC,20,3)
            torus(m,c+n*42,n,22,2.9,SUN,BRASS,24,6)
            dome(m,c+n*41,n,20.5,15,GOLD,BRASS,18,4)
            dome(m,c+n*53+u*7-v*4,n,4.3,2.3,'FFEAA2',BRASS,8,2)
            # Shadow reveal and small gold stars in the negative space over the join.
        for y in (87,226):
            lozenge(m,V((s*183,y,-37)),-s*Z,Y,6.4,10,3.1,SUN)


def tail():
    m=Part('03.1 | Concertina • midnight silk vanes','03 | Quarterdeck')
    # Full-width folded vanes, a sharply creased trailing edge and swept-back shoulders.
    # Rear outline tapers towards the uppermost plinth.
    for i in range(4):
        low=221+58*i
        front=119+i*4
        back=363-5*i
        width=164-i*2
        def ring(r,h,k=0):
            pts=[]
            for a in angles(28):
                nx,nz=spow(cos(a),.47),-spow(sin(a),.47)   # +X cross -Z = Y
                z=(front+back)/2+nz*((back-front)/2+r)
                rise=26*(max(0,nz)**2)+13*abs(nx)**3+5*nx*nx*nz
                y=low+h+k*rise
                pts.append(V((nx*(width+r),y,z)))
            return pts
        rows=[]
        for j,(r,h,k,dye) in enumerate(((-20,-9,.22,INK),(-11,10,.36,'272031'),
                  (3,34,.65,'423249'),(6,42,.79,'171122'),(10,53,.92,'251C31'),(10,56,.94,'4B354A'),
                  (-13,57,.41,'1B1427'),(-26,59,.10,'302439'))):
            pts=ring(r,h,k)
            rows.append([m.v(p,tint(dye,.77+.35*(.5+.5*sin(5*a+.36*i)))) for p,a in zip(pts,angles(28))])
        for a,b in zip(rows,rows[1:]): m.stitch(a,b,LAC,False)
        m.cap(rows[0],LAC,True)
        m.cap(rows[-1],LAC)
        tube(m,ring(10,54.4,.93),3.4,'F59F28',BRASS,6,Y,True)
        # The dark crease is part of the vane's profile, with no second floating trim.
    # Deck for the rear foot. It is really seated on the last slab.
    plaque(m,V((0,449,242)),X,-Z,133,88,27,VELVET,LAC,7,3.2)
    plaque(m,V((0,469,242)),X,-Z,128,83,9,HONEY,BRASS,2.9,3.2)
    plaque(m,V((0,475,242)),X,-Z,124,79,9,GRAPE,LAC,3,3.2)
    m=Part('03.2 | Footlights • tail escutcheon','03 | Quarterdeck')
    c=V((0,175,333))
    plaque(m,c,X,Y,135,83,16,BRONZE,BRASS,6,3.65)
    plaque(m,c+Z*11,X,Y,130,78,11,GOLD,BRASS,4,3.65)
    plaque(m,c+Z*19,X,Y,122,72,11,INK,LAC,4,3.55)
    for h in (-26,0,26):
        b=V((0,183+h,361))
        w=76+h*.24
        plaque(m,b,X,Y,w+10,10,6,'55226B',LAC,2.5,3.4,20)
        tube(m,[b+Z*5-X*w,b+Z*5+X*w],5.2,'E98BFF',EM_V,8)
        for sign in (-1,1):
            dome(m,b+Z*5+X*(sign*w),X*sign,5.2,5,'FDBBFF',EM_V,8,2)
        # The rising white filament is parented to a separate non-uniform pulse.
        m.bone='Marquee'
        tube(m,[b+Z*10-X*(w-2),b+Z*10+X*(w-2)],1.73,'FFF2F9',EM_P,6)
        m.bone='Carriage'
    for x in (-107,107):
        for y in (135,216): stud(m,V((x,y,362)),Z,4.3)
    for i in range(-6,7):
        a=V((i*10,124,363))
        tube(m,[a-X*2-Y*6,a+X*2+Y*6],2.45,'41304C',LAC,5)
    plaque(m,V((0,93,328)),X,Y,92,14,17,HONEY,BRASS,5,3.5,20)
    for x in (-68,68):
        stud(m,V((x,93,345)),Z,5.5)
    for s in (-1,1):
        # Scalloped rear fender with returning violet streaks visible in side view.
        n=s*X
        for k in range(3):
            pts=bez([V((158*s,162+13*k,210)),V((170*s,211+18*k,240)),
                     V((163*s,207+20*k,302)),V((146*s,209+21*k,345))],11)
            tube(m,pts,[1.4,2,3.2,4,4.2,4.5,4.45,4.25,4.25,4.1,3.9,3.5],
                 LUX,EM_V,6,n)
        # A full arch and a dark inner backing clear the tyre by seven millimetres.
        rows=[]
        for i in range(15):
            a=-1.19+i*2.20/14
            d=Y*cos(a)+Z*sin(a)
            centre=V((0,76,267))
            rows.append([m.v(centre+n*x+d*r,c0) for x,r,c0 in
                        ((115,83,INK),(172,84,'261E33'),(193,87,'49394F'),
                         (194,94,VELVET),(172,102,'3A304A'),(123,102,INK))])
        for a,b in zip(rows,rows[1:]): m.stitch(a,b,LAC,True,True,s<0)
        m.cap(rows[0],LAC,s>0)
        m.cap(rows[-1],LAC,s<0)
        arc(m,V((s*194,76,267)),X,94,-1.19,1.01,3.4,GOLD,BRASS,14,6,Y)

def sun_and_silk():
    for s in (-1,1):
        side='L' if s<0 else 'R'
        n=V((s*.97,.082,.23)).normalized()
        u=Y.cross(n).normalized()
        v=n.cross(u)
        c=V((s*177,362,210))
        m=Part('03.3 | '+side+' • laughing sol medallion','03 | Quarterdeck')
        def face(x,y,z):
            return c+u*x+v*y+n*z
        disc(m,c-n*6,n,54,27,VELVET,LAC,30,5)
        # Alternating long and short leaves fold around raised central ribs.
        for j,a in enumerate(angles(18,pi/2)):
            r=polar(u,v,a)
            t=polar(u,v,a+pi/2)
            length=94 if j%2==0 else 77
            start=c+r*46
            tip=c+r*length+n*(12 if j%2==0 else 7)+t*(3 if j%2 else -2)
            rim=[start-t*11+n*3,c+r*61-t*7+n*6,tip,c+r*60+t*8+n*6,start+t*11+n*3]
            hi=c+r*58+n*18
            lo=c+r*58-n*4
            for k,p in enumerate(rim):
                q=rim[(k+1)%5]
                m.flat([p,q,hi],[[BRONZE,HONEY,SUN],[HONEY,GOLD,SUN],[GOLD,SUN,'FFF1A3'],
                        [BRONZE,HONEY,SUN],[DEEP,HONEY,GOLD]][k],BRASS)
                m.flat([q,p,lo],[BRONZE,HONEY,DEEP],BRASS)
        disc(m,c+n*9,n,54,16,HONEY,BRASS,36,3)
        torus(m,c+n*18,n,50.5,4.2,SUN,BRASS,36,7)
        torus(m,c+n*20,n,45.5,2.5,'843009',BRASS,32,5)
        dome(m,c+n*18,n,46.3,21.7,'F9AA21',BRASS,28,6,u,46)
        # Low-relief cheek pads and the raised cupid's bow sit on the domed face.
        def surface(x,y):
            return 18+21.7*sqrt(max(0,1-(x*x+y*y)/(46.3**2)))
        def stroke(xys,width,c0,mat=BRASS,offset=1.8,steps=8):
            pts2=bez([V((x,y,0)) for x,y in xys],steps)
            pts=[face(p.x,p.y,surface(p.x,p.y)+offset) for p in pts2]
            rad=[width*(.26+.74*sin(pi*i/steps)**.54) for i in range(steps+1)]
            tube(m,pts,rad,c0,mat,6,n)
        for a in (-1,1):
            p=face(23*a,-5,surface(23*a,-5)-3.8)
            dome(m,p,n,12.6,6.3,'FA9F19',BRASS,14,4,u,8.9)
            stroke([(7*a,19),(15*a,28),(25*a,25),(30*a,18)],2.25,'95410D',offset=1.1)
            stroke([(7*a,20.5),(15*a,29.2),(25*a,26),(30*a,19)],1.25,'FFD978',offset=1.52)
            # Eyes close into crescents in the held Charge pose.
            eye=joint('Laugh_'+side+('A' if a<0 else 'B'),face(18*a,9,36),'Carriage','Cabinet',9)
            m.bone=eye
            dome(m,face(17*a,9,surface(17*a,9)-.3),n,8.3,3.4,'592218',SAT,14,3,u,4.85)
            dome(m,face(16*a,9,surface(16*a,9)+1.6),n,4.8,2.4,'1F101E',SAT,12,3,u,4.1)
            stud(m,face(16*a-1.3,10.5,surface(16*a-1.3,10.5)+4.02),n,1.5,EM_C,CREAM)
            m.bone='Carriage'
            stroke([(7*a,7),(15*a,18),(23*a,17),(29*a,8)],2.35,'68230D',offset=2.13)
            stroke([(8*a,9),(17*a,20),(25*a,16),(30*a,8)],1.6,'FFCF61',offset=2.32)
            stroke([(22*a,-10),(27*a,-6),(31*a,-7)],1.5,'B34813',offset=3.25,steps=6)
        dome(m,face(0,1.1,37),n,6.2,8,'F8AE26',BRASS,16,4,u,10.6)
        dome(m,face(0,-2.8,41),n,8.4,8.3,'FFBE3D',BRASS,16,4,u,5.8)
        stroke([(-6,-5),(0,-9),(6,-5)],1.35,'9A3A0B',offset=3.3,steps=7)
        # A crescent smile with a narrow ivory edge and a gold lower lip.
        rows=[]
        for i in range(17):
            f=i/16
            x=-24+48*f
            t=sin(pi*f)**.8
            top=-8-6.5*t
            bottom=top-8.8*t-.25
            row=[]
            for y,dye in [(bottom,'64201A'),(top-3.7*t-.16,'3B1319'),
                          (top-3.4*t-.10,'FAD880'),(top,'FFF3BD')]:
                row.append(m.v(face(x,y,surface(x,y)+3),dye))
            rows.append(row)
        for a,b in zip(rows,rows[1:]):m.stitch(a,b,SAT,True,False,True)
        stroke([(-25,-8),(-13,-29),(13,-29),(25,-8)],1.7,'F8AD23',offset=2.9)
        stroke([(-16,-24),(0,-34),(16,-24)],1.6,'FFCE54',offset=1.6)
        # Pleated scarlet bow. The loops return to the knot and have closed backs.
        tie=c-v*64+n*21
        name=joint('Bow_'+side,tie,'Carriage','Cabinet',20)
        m=Part('03.4 | '+side+' • pleated ruby bow','03 | Quarterdeck','Cabinet',name)
        for a in (-1,1):
            rows=[]
            for k in range(7):
                t=k/6
                row=[]
                for j in range(12):
                    angle=tau*j/12
                    b=cos(angle)
                    z=sin(angle)*(6+7*t)+3.1*t*cos(3*pi*b)
                    p=tie+u*a*(7+t*(33+3*b))+v*(b*(8+15*t)+3*t)+n*(z-3*t)
                    dye=mix(WINE,ROSE,.19+.61*max(0,sin(angle))+.16*cos(b*pi*3))
                    row.append(m.v(p,dye))
                rows.append(row)
            for r0,r1 in zip(rows,rows[1:]):m.stitch(r0,r1,SAT,True,True,a<0)
            m.cap(rows[0],SAT,a>0)
            m.cap(rows[-1],SAT,a<0)
            # Accented fold and folded fishtail ends.
            tube(m,bez([tie+u*a*8+v*4+n*6,tie+u*a*23+v*12+n*8,
                         tie+u*a*38+v*17+n*5],6),[.7,1.2,1.4,1.5,1.3,1.1,.65],ROSE,SAT,5)
            tab=[tie+u*a*x+v*y+n*z for x,y,z in
                ((2,-4,-2),(16,-6,-4),(35,-34,-5),(24,-31,-2),(20,-43,1),(10,-25,2))]
            mid=tie+u*a*17-v*19+n*6
            for k,p in enumerate(tab):
                q=tab[(k+1)%len(tab)]
                m.flat([p,q,mid],[[WINE,RED,ROSE],[RED,'D0123C',WINE]][k%2],SAT,flip=a>0)
                m.flat([q,p,mid-n*4],WINE,SAT,flip=a>0)
        dome(m,tie+n*5,n,11,11,'DC0F36',SAT,14,5,u,13)
        tube(m,bez([tie-u*6+v*8+n*10,tie-u*8+n*15,tie-u*4-v*9+n*10],5),
             1.2,'FF5371',SAT,5)


# ——— Paper engineering and the polished gumball drum ——————————————————————
def chip(m,o,u,v,r,dye,kind=0,aspect=1,fold=.14,mat=PAP):
    """Small folded sheets, deckle-corner tickets and die-cut stars. Two-sided paper stock."""
    n=u.cross(v).normalized()
    if kind==2:
        pts=[(cos(a)*k,sin(a)*k) for j,a in enumerate(angles(12,pi/2)) for k in [(1 if j%2==0 else .65)]]
    elif kind==1:
        pts=[(-.80,-1),(.79,-1),(1,-.68),(1,.70),(.77,1),(-.74,1),(-1,.75),(-1,-.71)]
    elif kind==3:
        pts=[(0,-1),(.83,-.06),(.0,1),(-.83,.06)]
    elif kind==4:
        pts=[(-.91,-1),(0,-.8),(.9,-1),(1,.93),(.0,.78),(-1,1)]
    else:
        pts=[(-1,-1),(0,-1),(1,-1),(1,1),(0,1),(-1,1)]
    ring=[]
    for i,(a,b) in enumerate(pts):
        p=o+u*(a*r)+v*(b*r*aspect)+n*(r*fold*(abs(a)-.3+b*a*.24))
        ring.append(m.v(p,tint(dye,.925+.115*b+.085*a)))
    if kind==0:
        m.poly([ring[i] for i in (0,1,4,5)],mat)
        m.poly([ring[i] for i in (1,2,3,4)],mat)
    elif kind==3:
        m.poly((ring[0],ring[1],ring[2]),mat)
        m.poly((ring[0],ring[2],ring[3]),mat)
    else:
        mid=m.v(o-n*(fold*r*.26),tint(dye,1.055))
        for i in range(len(ring)):
            m.poly((ring[i],ring[(i+1)%len(ring)],mid),mat)
def caskr(z):
    return 159 - .0048*max(0,abs(z)-154)**2
TUMBLE=[]
def drum():
    m=Part('04.1 | Bell jar • optical shell','04 | Glass and paper','Glass')
    zs=[-252,-243,-230,-213,-190,-169,-154,154,169,190,213,230,243,252]
    lathe(m,CASK,Z,[(caskr(z),z,mix('86A8DA','E7F5FF',.3+.68*(1-abs(z)/256))) for z in zs],
          GLS,40,caps=True)
    m=Part('04.2 | Bell jar • curved reflections','04 | Glass and paper')
    # Laid-on enamel glints follow the cylindrical wall. Interrupt them around the lid.
    for s in (-1,1):
        def wall(a,z,extra=1.4):
            return CASK+V((s*sin(a),cos(a),0))*(caskr(z)+extra)+Z*z
        def streak(z0,z1,a0,da,w,dye,mat):
            rows=[]
            for i in range(13):
                t=i/12
                a=a0+da*t+.016*sin(pi*t)
                z=z0+(z1-z0)*t
                b=.001+w*sin(pi*t)**.74
                rows.append([m.v(wall(a+d,z),tint(dye,.55+.45*sin(pi*t))) for d in (-b,b)])
            for a,b in zip(rows,rows[1:]): m.stitch(a,b,mat,True,False,s>0)
        streak(-222,-74,.72,.032,.021,'D3E6FA',SAT)
        streak(-131,-52,.83,.015,.014,'FAFDFF',EM_C)
        streak(-217,-144,.99,-.087,.061,'E8F3FF',SAT)
        streak(-28,38,.865,.032,.011,'FFEFFF',SAT)
        streak(91,178,.80,.09,.025,'BBE8FF',SAT)
        for a,z,r in [(1.025,-128,3.8),(.984,-113,2.5),(.86,65,2.9)]:
            n=V((s*sin(a),cos(a),0))
            dome(m,wall(a,z),n,r,1.6,'FFF3FC',EM_C,8,2,Z,r*.62)
    m=Part('04.3 | Gumball • shoulder rings and velvet liner','04 | Glass and paper')
    # Opaque inner core keeps the far side out of the sight line through tiny gaps.
    m.bone='Gather'
    lathe(m,CASK,Z,[(65,-247,'471B43'),(88,-194,'772F59'),(92,-141,'4D2153'),
          (92,152,'472149'),(75,215,'76264B'),(65,248,'44173E')],RUB,20,caps=True)
    m.bone='Carriage'
    for sign in (-1,1):
        z=-68+sign*205
        p=V((0,355,z))
        # A profiled band slopes inward with the glass shoulder.
        lathe(m,p,Z*sign,[(138,-13,INK),(151,-13,'38273C'),(155,-10,HONEY),
              (156,-7,SUN),(154,-5,BRONZE),(150,5,GRAPE),(148,8,'1F192A'),
              (148,9,GOLD),(146,13,HONEY),(136,14,DEEP)],BRASS,40,closed=True,shade=.15)
        for a in angles(18,pi/18):
            d=polar(Y,X,a)
            stud(m,p+d*152,d,3.5,BRASS,HONEY)
        end=CASK+Z*sign*244
        lathe(m,end,Z*sign,[(82,-13,VELVET),(132,-13,INK),(131,-7,'584258'),
              (119,13,'3D2940'),(98,23,INK),(77,23,VELVET)],LAC,32,caps=True)
        torus(m,end+Z*sign*10,Z,117,4,HONEY,BRASS,32,6)
    # Jumbled near-wall paper is distributed over annuli. The annuli rotate with
    # different inertias. The show pieces also flutter around their own creases.
    for layer,(rows,around,depth,size,shallow,count) in enumerate(
            ((15,32,23,15,.49,3),(12,23,43,17.4,.70,2),(8,15,64,18,.78,1))):
        m=Part('04.'+str(4+layer)+' | Tumble • '+('surface','middle','deep')[layer],
               '04 | Glass and paper','Cabinet')
        names=[joint('Drum_'+str(layer+1)+'_'+str(i+1),CASK,'Gather','Hopper',16+5*i) for i in range(count)]
        for j in range(rows):
            z0=((j+.5)/rows-.5)*431
            phase=rng.uniform(-.37,.37)
            for i in range(around):
                z=z0+rng.uniform(-7,7)
                a=tau*(i+.43*(j%2))/around+phase+rng.uniform(-.048,.048)
                normal=polar(Y,X,a)
                p=CASK+Z*z+normal*(caskr(z)-depth+rng.uniform(-4,3))
                size0=size*rng.uniform(.75,1.18)
                tangent0=Z.cross(normal)
                twist=Q(normal,rng.uniform(-1.48,1.48)) @ Q(tangent0,rng.uniform(-shallow,shallow))
                m.bone=names[(j+2*i)%count]
                dye=tint(rng.choice(PAPER),[1,.79,.54][layer]*rng.uniform(.85,1))
                shape=rng.choices([0,1,2,3,4],[.31,.36,.13,.12,.08])[0]
                if layer==2: shape=0
                if layer==1 and i%3: shape=(0,3)[i%2]
                chip(m,p,twist@tangent0,twist@Z,size0,dye,shape,rng.uniform(.76,1.24),
                     rng.uniform(-.23,.26))
    m=Part('04.7 | Tumble • hero stars and ticket stubs','04 | Glass and paper','Cabinet')
    for i in range(14):
        s=1 if i%2 else -1
        a=s*(.67+(i*1.94)%1.07)
        z=-172+(i//2)*52+8*sin(i*.85)
        n=polar(Y,X,a)
        p=CASK+n*(caskr(z)-14.5)+Z*z
        name=joint('Ticket_%02d'%(i+1),p,'Gather','Hopper',12)
        TUMBLE.append((name,n,z,a))
        m.bone=name
        twist=Q(n,i*2.173)
        chip(m,p,twist@Z.cross(n),twist@Z,15+(i%3),PAPER[(i*3+2)%len(PAPER)],
             (2,1,4,2,3)[i%5],1,.12)

def handle():
    m=Part('05.1 | Arch • enamel saddle and ferrules','05 | Handle and key')
    # The existing overhand glove was drawn around a 43 mm radius rising
    # 3 mm from z=75 to z=184. Keep its saddle and thumb return clear.
    def grip_y(z): return 651+(z-75)*3/109
    front=V((75,495,-204))
    back=V((75,479,281))
    for anchor in (front,back):
        lathe(m,anchor,Y,[(36,-28,INK),(61,-28,VELVET),(64,-8,'3F3049'),
              (62,0,INK),(55,20,GRAPE),(43,30,INK),(33,30,INK)],LAC,28,caps=True)
        band(m,anchor+Y*10,Y,58,26,GOLD,24,10,3)
        torus(m,anchor+Y*25,Y,45,3.2,BRONZE,BRASS,24,5)
    # Shoulder strut under the front foot follows the gumball drum.
    lathe(m,V((0,355,-204)),Z,[(148,-18,VELVET),(161,-17,GRAPE,BRASS),
          (166,-13,HONEY,BRASS),(166,-9,SUN,BRASS),(163,-7,INK),
          (163,7,'342641',BRASS),(166,9,HONEY,BRASS),(166,12,GOLD,BRASS),
          (160,16,BRONZE),(147,17,INK)],LAC,34,closed=True,shade=.22)
    # Smooth arch on the thumb side, corrugated black leather on the forward bend.
    c=V((75,grip_y(188),188))
    path=bez([back+Y*17,V((75,605,302)),V((75,656,279)),c],18)
    tube(m,path,[37+2.8*i/18 for i in range(19)],
         [mix('211A2C','392D42',.5+.35*sin(i*.42)) for i in range(19)],LAC,18,X)
    path=bez([front+Y*18,V((75,617,-202)),V((75,646,-118)),V((75,grip_y(-36),-36))],48)
    rad=[35.2+4.95*(.5+.5*cos(i*pi/2)) for i in range(49)]
    dye=[mix('140F21','514057',(.5+.5*cos(i*pi/2))*.94) for i in range(49)]
    tube(m,path,rad,dye,LAC,16,X)
    # The 12 raised bellows are integral to this sweep.
    d=V((0,3/109,1)).normalized()
    for z in (-36,190):
        p=V((75,grip_y(z),z))
        band(m,p,d,43.8,18,GOLD,24,0,2.1)
        torus(m,p+d*(-5.7 if z<0 else 5.7),d,43.3,1.45,'AA5015',BRASS,24,5)
    # Slight swell between welt lines. No projecting studs under the glove.
    rows=[(-32,38.5,'E3A25C'),(-26,42,'FFDEA1')]
    for z in range(-23,181,8):
        f=.5+.5*cos((z-16)*tau/44)
        rows.append((z,42.9-.85*f,mix('FFE8C5','F4C893',f*.55)))
    rows.extend([(183,42,'F2C78B'),(188,39,'C38751')])
    lathe(m,V((75,grip_y(0),0)),d,[(r,z,c) for z,r,c in rows],SAT,20,caps=True,shade=.20)
    for z in (-6,38,82,126,170):
        torus(m,V((75,grip_y(z),z)),d,42.15,.8,'FFEAD0',SAT,16,4)
    # A fixed saddle clears the glass. The entire top, collet and winding key
    # open together on the forward hinge, leaving the operator's right hand free.
    m=Part('05.2 | Bell jar • brass refill seat','05 | Handle and key')
    lathe(m,SEAT,Y,[(86,-74,VELVET),(104,-65,INK),(110,-39,'35263B'),
          (112,-14,INK),(113,-8,BRONZE,BRASS),(111,-4,GOLD,BRASS),
          (105,-1,SUN,BRASS),(86,-1,HONEY,BRASS),(82,-4,DEEP),(82,-9,INK)],
          LAC,32,closed=True)
    disc(m,SEAT-Y*2.2,Y,86,3.4,'120D24',LAC,30)
    torus(m,SEAT-Y*.3,Y,73,1.65,TURQ,EM_T,30,4)
    for i,a in enumerate(angles(8)):
        r=polar(X,-Z,a)
        d=polar(X,-Z,a+pi/2)
        lozenge(m,SEAT+r*58+Y*.25,r,d,7.8,3.2,1.2,HONEY,BRASS)
    disc(m,HINGE,X,7.2,98,HONEY,BRASS,12,1.8)
    for side in (-1,1):
        disc(m,HINGE+X*(side*38),X,10.2,15,GOLD,BRASS,12,2.2)
        stud(m,HINGE+X*(side*49),X*side,4.6)
    m=Part('05.3 | Floating lid • midnight dome and rivets','05 | Handle and key','Cabinet','Hatch')
    disc(m,HINGE,X,9.6,53,GRAPE,LAC,12,1)
    # Ivory underside with a starburst that becomes visible as the lid rises.
    lathe(m,SEAT,Y,[(69,1.5,'F5BC65',BRASS),(91,1.5,BRONZE,BRASS),
          (104,1.5,SUN,BRASS),(110,4,HONEY,BRASS),(110,13,GOLD,BRASS),
          (107.5,16,SUN,BRASS),(97,16,HONEY),(92,19,'48314B'),
          (64,23,'36283E'),(35,25,INK)],LAC,36,caps=True)
    for a in angles(16,pi/16):
        d=polar(X,-Z,a)
        stud(m,SEAT+d*109.7+Y*8.5,d,3.6,BRASS,HONEY)
    for a in angles(10):
        r=polar(X,-Z,a)
        d=polar(X,-Z,a-pi/2)
        lozenge(m,SEAT+r*48+Y*1.48,r,d,15,4,1.1,GOLD,BRASS)
    torus(m,SEAT+Y*17,Y,96,2.8,'FCB23B',BRASS,32,5)
    disc(m,WIND-Y*5,Y,39,13,HONEY,BRASS,24,2.3)
    disc(m,WIND+Y*1,Y,33,10,VELVET,LAC,24,2)
    torus(m,WIND+Y*6,Y,27,3,GOLD,BRASS,24,5)
    # Open key; both eyelets have actual bores and an inner reflected band.
    m=Part('05.4 | Clockwork • double-eye winding key','05 | Handle and key','Cabinet','Key')
    lathe(m,WIND,Y,[(18,0,BRONZE),(21,4,GOLD),(20,10,SUN),(13,12,HONEY),
          (11,20,GOLD),(11,31,HONEY),(18,38,SUN),(18,45,BRONZE)],BRASS,18,caps=True)
    u=V((.56,0,.828)).normalized()
    n=u.cross(Y)
    p=WIND+Y*52
    for s in (-1,1):
        o=p+s*34*u
        lathe(m,o,n,[(15,-7,HONEY),(17,-10,SUN),(28,-10,GOLD),(31,-7,SUN),
              (31,7,HONEY),(28,10,SUN),(17,10,GOLD),(15,7,HONEY)],BRASS,
              24,closed=True,u=u,shade=.22)
        torus(m,o+n*9,n,24.7,1.35,'FFCE5D',BRASS,24,5)
    plaque(m,p-n*9,u,Y,21,17.5,18,GOLD,BRASS,4.5,3.0,20)
    for s in (-1,1):
        dome(m,p+n*9*s,n*s,6.4,4.9,HONEY,BRASS,12,3)
        stud(m,p+n*13*s,n*s,2.75,BRASS,SUN)


# ——— Circus stripe, marigold flower and a double-sided crystal crown ———————
def throat():
    m=Part('06.1 | Candy cane • spiral enamel','06 | Gramophone','Flower')
    lathe(m,NECK,F,[(94,-10,INK),(112,7,'392338'),(115,16,WINE),(95,32,RED),
          (90,82,RED),(89,154,RED),(92,208,RED),(97,225,VELVET),(93,252,GRAPE)],
          SAT,36,caps=True)
    # Three continuous red and three ivory enamel ribbons. Boundaries are actual
    # helices, with a fine bevel rather than an image painted on a cylinder.
    for j in range(6):
        red=j%2==0
        rows=[]
        for k in range(16):
            t=k/15
            h=29+t*191
            r=94+7.5*(2*t-1)**2
            row=[]
            for f in (0,.025,.20,.42,.68,.97,1):
                a=(j+f)*pi/3+(t-.5)*tau*.89+.28
                d=radial(a)
                c0=mix('A9001D','F92B38',.54+.42*d.y) if red else mix('D18A52','FFF0CE',.64+.32*d.y)
                r1=r+1.35*sin(pi*f)**.43
                row.append(m.v(NECK+d*r1+F*h,tint(c0,.83+.17*sin(pi*f)**.29)))
            rows.append(row)
        for a,b in zip(rows,rows[1:]):m.stitch(a,b,SAT,True,False)
    m=Part('06.2 | Candy cane • parade cuffs','06 | Gramophone','Flower')
    for h in (19,222):
        p=NECK+F*h
        lathe(m,p,F,[(86,-27,INK),(104,-26,VELVET,BRASS),(110,-23,HONEY,BRASS),
                    (112,-20,SUN,BRASS),(112,-12,GOLD,BRASS),(108,-9,BRONZE),
                    (108,9,'26192F',BRASS),(112,12,SUN,BRASS),(112,20,HONEY,BRASS),
                    (108,23,SUN,BRASS),(102,26,BRONZE),(88,27,INK)],LAC,34,closed=True,shade=.15)
        for a in angles(12,.13):
            d=radial(a)
            stud(m,p+d*107.4,d,6.8,BRASS,GOLD)
    # Roll the lower throat onto the cowl.
    lathe(m,NECK-F*21,F,[(78,-15,INK),(124,-8,'291A31'),(126,-3,'503B50'),
          (120,9,INK),(102,17,VELVET),(78,17,INK)],LAC,32,closed=True)
    torus(m,NECK-F*12,F,120,5,HONEY,BRASS,32,6)
    # A pair of gold cast saddles, returning into the front of the coach.
    for s in (-1,1):
        path=bez([V((s*125,223,-342)),V((s*105,227,-371)),V((s*87,252,-376)),
                  NECK+F*67-H*75+X*(s*56)],9)
        tube(m,path,13,GRAPE,LAC,9,X)
        tube(m,[p+X*(s*9) for p in path],4.2,GOLD,BRASS,6,X)

# Discrete meridian shared by the brass skins, rim roll, sockets and filigree.
PETALS=12
RES=PETALS*8
FLARE=[(-9,91),(9,96),(29,102),(51,110),(76,121),(99,134),(121,150),
       (142,168),(161,189),(179,211),(195,233),(209,253),(221,271),(231,287)]
def meridian(t):
    t=clamp(t)
    x=t*(len(FLARE)-1)
    i=min(len(FLARE)-2,int(x))
    f=x-i
    return tuple(a+(b-a)*f for a,b in zip(FLARE[i],FLARE[i+1]))
def fluted(t,a,side=0):
    h,r=meridian(t)
    d=(.5+.5*cos(PETALS*a))**.45
    at=a-.083*(1-t)**2
    swell=clamp((t-.015)/.985)**1.25
    radius=r+(d-.55)*26*swell
    forward=h+(d-.41)*11*swell
    # Offset normal points into the flower. Negative offsets are on its exterior.
    tilt=.28+.80*t
    normal=F*sin(tilt)-radial(at)*cos(tilt)
    return BASE+radial(at)*radius+F*forward+normal*side
def flower():
    m=Part('06.3 | Marigold • fluted inner and outer skins','06 | Gramophone','Flower','Bloom')
    # Distinct painted light ramps inside and behind the scallops. The flutes
    # cast a darker reflected stripe at each valley, with a bright opposing lip.
    face=['210E28','301128','3B1733','4F1B39','712136','8E3424','AC4610',
          'CA610F','DF750D','EE8D14','F39B21','F9A82A','FFA326','FFBC41']
    back=['673210','73320C','B4530F','F28A19','DF710D','BC530A','C95B0C',
          'D47810','E98B18','E17B12','C4540B','C95C10','E5850C','FFBE44']
    rings=[]
    for side,ramp in ((1,face),(-1,back)):
        rows=[]
        for k,c0 in enumerate(ramp):
            t=k/(len(ramp)-1)
            ring=[]
            for j,a in enumerate(angles(RES)):
                bandlight=[.88,1.02,1.16,.96,.48,.61,.72,.8][j%8]
                if side<0: bandlight=[.85,.70,.59,.79,1.18,.95,.91,1.02][j%8]
                val0=(.91+.16*cos(a-.45))*(1+(bandlight-1)*(.42+.58*t))
                dye=tint(c0,val0)
                if side>0 and j%8==3: dye=mix(dye,'FFC34C',.21*t)
                ring.append(m.v(fluted(t,a,side*3.5),dye))
            rows.append(ring)
        for a,b in zip(rows,rows[1:]):m.stitch(a,b,BRASS,True,True,side>0)
        rings.append(rows)
    m.stitch(rings[0][0],rings[1][0],BRASS,True)
    m.stitch(rings[1][-1],rings[0][-1],BRASS,True)
    m=Part('06.4 | Marigold • rolled scallops and chased ribs','06 | Gramophone','Flower','Bloom')
    # Keep each section normal tied to the local meridian all the way round the rim.
    rings=[]
    for j,a in enumerate(angles(RES)):
        p=fluted(1,a)
        t=fluted(1,a+.002)-fluted(1,a-.002)
        t.normalize()
        wide,deep=ortho(t,F)
        rings.append([m.v(p+polar(wide,deep,b)*7.5,
               tint(GOLD,.93+.28*cos(b)+.11*cos(a))) for b in angles(8)])
    for j,r in enumerate(rings):m.stitch(r,rings[(j+1)%RES],BRASS,True)
    def normal(t,a,side):
        tilt=.28+.80*t
        return (F*sin(tilt)-radial(a-.083*(1-t)**2)*cos(tilt))*side
    for side in (-1,1):
        chasing(m,[fluted(.961,a,side*4) for a in angles(RES)],
             [normal(.961,a,side) for a in angles(RES)],2.2,
             'FFD576' if side>0 else HONEY,closed=True)
    for j in range(PETALS):
        a=(j+.5)*tau/PETALS
        # Thin beaten-gold seams track the troughs, carrying round to the rear.
        for sign in (-1,1):
            rail=[fluted(k/13,a,sign*3.8) for k in range(1,14)]
            chasing(m,rail,[normal(k/13,a,sign) for k in range(1,14)],
                 [1.3+.21*k for k in range(1,14)],
                 [mix(BRONZE,SUN,k/13) for k in range(1,14)])
        # Lily-like trefoil engraved in each bell leaf, with two turned ends.
        a=j*tau/PETALS
        for sign in (-1,1):
            def patch(dx,t,extra=0):
                aa=a+dx/meridian(t)[1]
                return fluted(t,aa,sign*(4.4+extra))
            start=.635 if sign==1 else .463
            end=.896 if sign==1 else .884
            steps=8
            pts=[patch(0,start+(end-start)*i/steps) for i in range(steps+1)]
            chasing(m,pts,[normal(start+(end-start)*i/steps,a,sign) for i in range(steps+1)],
                 [.64,1.23,1.59,1.92,2.1,2.0,1.86,1.5,1.1],
                 'FFE085' if sign>0 else 'F7A426')
            for ss in (-1,1):
                q=bez([V((1,.761,0)),V((ss*19,.715,0)),V((ss*27,.795,0)),
                       V((ss*18,.859,0)),V((ss*10,.844,0)),V((ss*11,.80,0))],7)
                stem=[patch(p.x,p.y,.35) for p in q]
                chasing(m,stem,[normal(p.y,a,sign) for p in q],
                     [1.4,1.9,2.25,2.34,2.25,1.9,1.55,1.1],
                     'FFCC58' if sign>0 else 'CC6213',bury=1.55)
                norm=(F*.835-radial(a)*.55)*sign
                stud(m,stem[-1],norm,2.45,BRASS,SUN)
            ps=[patch(dx,t,.7) for dx,t in [(0,.847),(7,.879),(0,.913),(-7,.879)]]
            peak=patch(0,.879,3.1)
            for i,p in enumerate(ps):
                m.flat([p,ps[(i+1)%4],peak],[HONEY,GOLD,SUN],BRASS,flip=sign<0)

CRYSTALS=[]
def crown():
    for j in range(5):
        a=(j-2)*tau/PETALS
        t=tangent(a)
        d=radial(a)
        root=fluted(1,a)-d*6-F*5
        width=[24,31,36,31,24][j]
        length=[84,117,137,117,84][j]
        up=(d-F*(.16+.07*abs(j-2))).normalized()
        u=-t
        n=u.cross(up)
        name=joint('Petal_%d'%(j+1),root,'Bloom','Flower',34)
        light=joint('Lustre_%d'%(j+1),root+up*length*.55,name,'Flower',12)
        CRYSTALS.append((name,light,t,up,n))
        m=Part('07.%d | Aurora • '%(j+1)+['dawn','rising','zenith','falling','dusk'][j],
               '07 | Crystal crown','Flower',name)
        lathe(m,root,up,[(6,-9,BRONZE),(12,-7,HONEY),(13,3,GOLD),(10,10,SUN),(6,15,HONEY)],
              BRASS,12,caps=True)
        torus(m,root+up*8,up,10.4,2.3,GOLD,BRASS,12,5)
        def gem(x,y,z=0): return root+u*(x*width)+up*(y*length)+n*(z*width)
        outline=[(0,.03),(.78,.275),(1,.53),(.77,.69),(0,1),(-.74,.70),(-1,.52),(-.76,.27)]
        palette=['9DFFE7','1DFFDC','13CFFF','534DFF','FDEFFF','CA74FF','7767FF','3FFFD6']
        # Solid 3/4 carat bevel. Polished gold collet reads from the back as well.
        rows=[]
        for dist,factor,c0 in [(-.13,1,HONEY),(-.08,1.045,SUN),(.08,1.045,HONEY),(.13,1,GOLD)]:
            rows.append([m.v(gem(x*factor,.5+(y-.5)*factor,dist),c0) for x,y in outline])
        for b,e in zip(rows,rows[1:]):m.stitch(b,e,BRASS,False)
        for sign in (-1,1):
            rim=[gem(x,.5+(y-.5)*.998,sign*.13) for x,y in outline]
            inner=[gem(x*.70,.5+(y-.5)*.75,sign*.36) for x,y in outline]
            centre=gem(0,.505,sign*.61)
            colors=['38FFC1','00EEBB','2164FF','4521CF','F5A4FF','4B3DDD','2851C1','13DDDA']
            for k in range(8):
                e=(k+1)%8
                bright=.95+.27*sin(j+k*3.74+sign*.71)
                hi=tint(palette[k],bright)
                mid=tint(colors[e],bright*.86)
                m.flat([rim[k],rim[e],inner[e]],[hi,palette[e],mid],GEM,sign<0)
                m.flat([rim[k],inner[e],inner[k]],[hi,colors[e],tint(colors[k],.64)],GEM,sign<0)
                m.flat([inner[k],inner[e],centre],[tint(colors[k],bright),mid,
                        ['09C4D9','2245F4','241798','482AEF','663FFF','4528A7','1281CE','18C9BD'][k]],GEM,sign<0)
            tube(m,rim,1.45,'FFC351',BRASS,5,n,True)
            # Little lead-light seams across the facets and a moving internal glint.
            for k in (0,2,4,6):
                tube(m,[rim[k]+n*sign*.55,inner[k]+n*sign*.68,centre+n*sign*.56],
                     [.7,.98,.53],'E2FCFF',EM_C,5,t)
            tube(m,[inner[3],inner[4],inner[5]],[.72,1,.7],'FF9EFC',EM_P,5,t)
            m.bone=light
            if sign==1:
                # Two little crown stars live inside each prism at rest. Their
                # driver is also the physical light insert on both cut faces.
                glint(m,gem(.0,.957,.01),u,up,width*.44,'C8FBFF',EM_C)
                glint(m,gem(.17,.922,.02),u,up,width*.21,'FFF4BB',EM_T)
            glint(m,centre+n*sign*2.9,u*sign,up,width*.63,'FFF8FF',EM_C)
            # Secondary faceted glints emerge up the outer edges of the crown.
            glint(m,gem(.32,.76,sign*.34),u*sign,up,width*.33,'FFF3CD',EM_C)
            glint(m,gem(-.54,.36,sign*.34),u*sign,up,width*.24,'C8FFFF',EM_T)
            tube(m,[gem(0,.137,sign*.38),gem(0,.39,sign*.61),gem(0,.54,sign*.658)],
                 [1.5,3.0,1.0],'96FDFB',EM_T,5,t)
            m.bone=name


# ——— The little eclipse and its paper orrery ——————————————————————————————
OU=-X*cos(.395)+H*sin(.395)
OV=X*sin(.395)+H*cos(.395)
ORBITS=[]
def orbit_point(a,track):
    # An inclined elliptical carrier. Its far half really passes behind the disc.
    if track==0:
        return PORTAL+F*9+OU*(174*cos(a))+OV*(32*sin(a))+F*(53*sin(a))
    return PORTAL+F*4+OU*(144*cos(a))+OV*(59*sin(a)+12*cos(a))+F*(48*sin(a))

def eclipse():
    m=Part('08.1 | Syzygy • velvet night','08 | Paper orrery','Flower','Eclipse')
    # An actual closed, convex dark lens over a narrowing throat. Its outermost
    # edge is outlined twice so the eclipse reads without post-processing bloom.
    lathe(m,PORTAL,F,[(63,-153,'190920'),(79,-128,'200823'),(88,-72,'2C0B3A'),
          (102,-28,'340C4B'),(108,-9,'5C0E9D'),(110,-2,'992AFF'),
          (109,2,'591688'),(106,5,'220737'),(98,8,'10041E'),
          (82,12,'090313'),(58,14,'080311'),(25,15,'070412')],RUB,44,caps=True)
    torus(m,PORTAL+F*2.5,F,109,4.4,'C962FF',EM_V,52,7)
    torus(m,PORTAL+F*5.6,F,107.7,1.46,'FFE6FF',EM_C,52,5)
    m=Part('08.2 | Syzygy • sunbeams','08 | Paper orrery','Flower','Breath')
    trays=[]
    for r,h,dye in [(106,-1,'E745FF'),(113,-3,'A919FE'),(122,-7,'6314B5'),
                    (138,-15,'36075D'),(157,-28,'280E36')]:
        trays.append([m.v(PORTAL+F*h+radial(a)*r,tint(dye,.72+.48*rng.random())) for a in angles(72)])
    # Along the increasing radius, the winding points in towards the viewer.
    for i,(a,b) in enumerate(zip(trays,trays[1:])):m.stitch(a,b,EM_S if i<2 else SAT,True,True,True)
    for i,a in enumerate(angles(84,.067)):
        d=radial(a)
        t=tangent(a)
        r=rng.uniform(118,145)+(13 if i%9==0 else 0)
        w=rng.uniform(.8,3.3)
        a0=PORTAL+F*.7+d*109
        tip=PORTAL+d*r+F*(-(r-109)*.34+1)+t*rng.uniform(-4,4)
        m.flat([a0+t*w,tip,a0-t*w],['DE62FF','5519D8','B831FF'],EM_S)
        if i%13==0:
            glint(m,PORTAL+d*113+F*6,-t,d,6+i%5,'FFE9FF',EM_C)
    m=Part('08.3 | Ellipses • candy floss and spun gold','08 | Paper orrery','Flower','Eclipse')
    for k in (0,1):
        tube(m,[orbit_point(a,k) for a in angles(56)],1.18 if not k else .75,
             'FF97E7' if not k else 'FFCA61', EM_P if not k else BRASS,5,OV,True)
    for i in range(13):
        k=i%2
        a=tau*i/13+(k*.113)
        pos=orbit_point(a,k)
        name=joint('Orbit_%02d'%(i+1),pos,'Eclipse','Orrery',9)
        ORBITS.append((name,a,k,pos))
        m.bone=name
        d=Q(F,i*2.1+.16)
        chip(m,pos,d@OU,d@OV,8.9+(i%4)*1.5,PAPER[(i*7+2)%len(PAPER)],(1,2,0,3,1)[i%5],1.04,.11)
    m.bone='Eclipse'
    for i in range(22):
        a=rng.random()*tau
        k=i%2
        o=orbit_point(a,k)
        glint(m,o+OV*rng.uniform(-6,6),OU,OV,rng.uniform(1.1,3.3),
              'FFE9A2' if i%2 else 'FFA2EF',EM_G if i%2 else EM_P)

# Each loose airborne shape has one rigid joint. They need no engine particles,
# material parameter animation or scripts. Rest centres live INSIDE the eclipse.
FLIGHT=[]
def airborne():
    m=Part('09.1 | Encore • folded chits, foils and streamers','09 | Confetti','Flight')
    for i in range(46):
        a=i*2.399963+.14
        pos=PORTAL-F*65+radial(a)*(9+i%4*2)
        streamer=i in (6,14,21,27,32,39,43)
        name=joint('Silk_%02d'%(i+1) if streamer else 'Fete_%02d'%(i+1),pos,'Bell','Confetti',8)
        m.bone=name
        dye=PAPER[(i*7+3)%len(PAPER)]
        d=radial(a)
        t=tangent(a)
        if streamer:
            # Tapered helical strip with a changing normal and curled ends.
            rows=[]
            for j in range(16):
                f=j/15
                q=3.5*pi*f+a
                p=pos+F*((f-.5)*122)+d*(cos(q)*14)+t*(sin(q)*14)
                normal=(d*cos(q)+t*sin(q)).normalized()
                w=6*(.62+.38*sin(f*pi))
                rows.append([m.v(p+normal*w*sign,tint(dye,(.88+.12*sign)*(.90+.10*sin(q)))) for sign in (-1,1)])
            for b,e in zip(rows,rows[1:]):m.stitch(b,e,PAP,True,False)
        else:
            kind=[1,0,2,3,4,2,0,1,3,0][i%10]
            r=rng.uniform(7.5,14.7)+(1.3 if kind==2 else 0)
            chip(m,pos,d,t,r,dye,kind,rng.uniform(.72,1.5),rng.uniform(-.27,.31))
        # The fold and its two little offcuts tumble together. Within a packet,
        # the two offcuts are pitched in opposing directions for changing glints.
        for j,sign in enumerate((-1,1)):
            q=Q(F,1.6*i+sign*.8) @ Q(t,.42*sign+.25*cos(i))
            offset=sign*(d*(28+9*sin(i*.93))+t*(17+6*cos(i*1.67)))+F*(13*cos(i+j))
            chip(m,pos+offset,q@d,q@t,5.8+2.4*((i+j)%3),PAPER[(7*i+5*j+8)%len(PAPER)],
                 (i+2*j)%5,.87+(.48 if j else 0),-.17)
        if i%3==1: glint(m,pos-t*27-d*17,d,t,6.5,'FFFACC',EM_C)
        FLIGHT.append(dict(name=name,a=a,rest=pos,stream=streamer,spread=rng.uniform(.45,1.13),
                   speed=rng.uniform(.73,1.10),twirl=rng.uniform(1.15,2.33),
                   spin=rng.uniform(.79,2.17)*(-1 if i%2 else 1),lift=rng.uniform(.53,1.1)))
    # Two concentric, counter-rotating sunwheels. Each tapered arc is a raised
    # band with a pearl, a short gold tail and a jewel-coloured leading edge.
    for k in range(2):
        m=Part('09.%d | Zodiac • '%(k+2)+('rose wheel' if not k else 'celestial wheel'),
               '09 | Confetti','Flight')
        c=PORTAL-F*(46+k*7)
        m.bone=joint(('Pinwheel','Afterglow')[k],c,'Bell','Flower',14)
        count=8 if k==0 else 5
        for i,a in enumerate(angles(count,.2*k)):
            hue=(EM_P,EM_C,EM_G,EM_C)[i%4] if not k else (EM_T,EM_C,EM_T,EM_P,EM_G)[i]
            arc0=[]
            for j in range(10):
                f=j/9
                theta=a-(1-f)*tau/count*(.73 if not k else .59)
                radius=(71 if not k else 68)+f*(6 if not k else 9)+2.9*sin(pi*f)
                p=c+radial(theta)*radius+F*(3*cos(f*pi+i))
                arc0.append(p)
            tube(m,arc0,[.21,.36,.48,.67,.85,.94,1.05,1.12,1.19,.66],
                 'F98ACA' if not k else '63DCFF',hue,4,F)
            d,t=radial(a),tangent(a)
            glint(m,arc0[-1],-t,d,6.1 if not k else 8.4,'FFF2D1',hue)
            if k==1:
                glint(m,c+radial(a+.15)*73,-t,d,2.3,'FFFFBD',EM_C)
                glint(m,c+radial(a-.22)*64,-t,d,1.8,'FFD66C',EM_G)
            p=c+d*65
            # Needle-shaped rim reflections, with an intentional gap between arcs.
            m.flat([p-t*1.15,c+d*91+t*5,p+t*1.05],['FFAF53','FFF4D1','FFDF8F'],hue)

# Each of the three long strips has six pose points along its length. The same
# geometry unfurls over the flower or whirls back down into the open hatch.
REFILL=[]
def topup():
    m=Part('09.4 | Caravan • three dancing silk streamers','09 | Confetti','Flight')
    for stripe in range(3):
        rows=[]
        for j in range(6):
            i=stripe*6+j
            a=i*2.399963
            p=CASK+V((-31+stripe*31,5,-125+j*50))
            name=joint('Refill_%02d'%(i+1),p,'Carriage','Confetti',9)
            m.bone=name
            REFILL.append((name,i,a,p))
            # The basis rows follow the path tangents. Blend the rows in
            # between, so the silk bends smoothly even on its fastest sweep.
            for sample in range(5 if j<5 else 1):
                local=sample/5
                u=(j+local)/5
                ww=(8.4+2.1*sin(pi*u))*(.63+.37*sin(pi*u)**.5)
                if j==5: ww=1.45
                shift=Z*(local*50)
                hue=['FF1981','00DFEA','FFAB10'][stripe]
                rim=['FFA4D6','97FEFF','FFECA2'][stripe]
                row=[m.v(p+shift-X*ww+Y*(1.5*sin(pi*u*3)),rim),
                     m.v(p+shift+Y*1.4,tint(hue,.85+.15*cos((j+local)*2.3))),
                     m.v(p+shift+X*ww-Y*(1.5*sin(pi*u*3)),rim)]
                if sample:
                    m.bends.append((row,name,'Refill_%02d'%(i+2),ease(local)))
                if rows:m.stitch(rows[-1],row,PAP,True,False)
                rows.append(row)
            # Loose tickets flying with the ribbon, including a rotating gilded star.
            for k in range(3):
                q=Q(Z,a+k*1.23) @ Q(Y,.60*sin(i*1.1+k))
                pos=p+(q@X)*(16+10*k)+Z*(9*cos(2*i+k))
                kind=(1,2,0,4,1,3)[(i+k)%6]
                chip(m,pos,q@X,q@Y,8.5+1.34*((i+2*k)%4),PAPER[(3*i+4*k+2)%len(PAPER)],
                     kind,1.31 if kind in (0,4) else 1,.20)
            if j%2==0: glint(m,p-X*23+Y*20,X,Y,6.5,'FFEC99',EM_C)

# ——— Motion score —————————————————————————————————————————————————————————
def phrase(x,keys):
    """Cushioned timing for individual theatrical gestures."""
    if x<=keys[0][0]: return keys[0][1]
    for (a,v),(b,w) in zip(keys,keys[1:]):
        if x<=b: return v+(w-v)*ease((x-a)/(b-a))
    return keys[-1][1]
def turns(x,keys):
    """Cubic travel with specified *velocities* (revolutions / second) at landmarks."""
    if x<=keys[0][0]: return keys[0][1]
    for (a,v,dv),(b,w,dw) in zip(keys,keys[1:]):
        if x<=b:
            t=(x-a)/(b-a)
            d=(b-a)/FPS
            return v+(w-v)*ease(t)+d*(dv*t*(1-t)**2-dw*t*t*(1-t))
    return keys[-1][1]

def score(clip,f):
    n=TAKE[clip]
    t=f/n
    phase=t*tau
    idle=load=snap=wake=crest=settle=keykick=quiver=blink=0.
    glow=drift=hatch=gather=keywind=0.
    if clip=='Idle':
        idle=sin(phase)
        crest=.085*idle+.025*sin(phase*2)
        quiver=.41*sin(phase*2)
        keykick=.145*sin(phase)
        spin=t
        orbit=t
        flow=.050*sin(phase)
        drift=1-cos(phase)
        blink=phrase(f,[(0,0),(66,0),(70,.97),(74,.14),(77,.03),(81,.72),(85,0),(120,0)])
    elif clip=='Burst':
        load=phrase(f,[(0,0),(2,.58),(5,0),(30,0)])
        snap=phrase(f,[(0,0),(2,-.15),(3,.24),(5,.66),(9,.24),(13,-.145),(18,.055),(25,0)])
        wake=phrase(f,[(0,0),(3,0),(6,.67),(10,.29),(15,-.19),(21,.065),(29,0)])
        crest=phrase(f,[(0,0),(2,-.16),(4,.68),(6,.78),(11,-.31),(16,.21),(21,-.058),(27,0)])
        settle=phrase(f,[(0,0),(4,0),(8,.7),(14,-.45),(20,.21),(25,-.065),(30,0)])
        keykick=phrase(f,[(0,0),(2,-.14),(6,.53),(10,-.37),(16,.19),(23,-.06),(30,0)])
        quiver=.58*sin(phase*3)*sin(pi*t)
        glow=phrase(f,[(0,0),(2,.38),(4,.79),(10,.42),(21,0)])
        spin=turns(f,[(0,0,.5),(3,.056,1.93),(9,.342,3.43),(17,.751,2.18),
                          (24,.95,.87),(27,.98,.31),(30,1,.5)])
        orbit=turns(f,[(0,0,.5),(4,.074,2),(14,.61,3.24),(24,.945,.75),(30,1,.5)])
        flow=phrase(f,[(0,0),(3,-.06),(11,.195),(17,.124),(22,-.043),(30,0)])
        blink=phrase(f,[(0,0),(2,.15),(5,.91),(11,.1),(15,0)])
    elif clip=='Charge':
        load=phrase(f,[(0,0),(13,.18),(29,.51),(45,.83),(60,1)])
        quiver=(.24+.69*t)*sin(phase*4)*sin(pi*t)**.45
        keykick=phrase(f,[(0,0),(11,-.13),(18,.12),(28,-.21),(37,.16),(45,-.12),(54,.11),(60,0)])
        crest=sin(phase*3)*sin(t*pi)*.10
        glow=.18*sin(phase*3)*sin(pi*t)
        spin=turns(f,[(0,0,.5),(18,.22,1.1),(40,.867,2.50),(60,2,3.63)])
        orbit=turns(f,[(0,0,.5),(26,.387,1.24),(49,1.32,3.43),(60,2,3.74)])
        flow=turns(f,[(0,0,.08),(24,.14,.72),(44,.53,1.44),(60,1,1.85)])
    elif clip=='Finale':
        load=phrase(f,[(0,1),(5,1.15),(10,0)])
        snap=phrase(f,[(0,0),(4,-.14),(6,.30),(9,1),(14,.76),(18,.88),(24,.28),
                          (32,-.19),(40,.12),(48,-.056),(62,0)])
        wake=phrase(f,[(0,0),(6,0),(11,1.0),(16,.57),(20,.9),(28,.32),
                          (36,-.33),(47,.16),(59,-.044),(71,0)])
        crest=phrase(f,[(0,0),(4,-.1),(6,.48),(10,1),(14,.73),(19,.94),(28,.39),
                           (36,-.24),(44,.125),(54,-.04),(68,0)])
        settle=phrase(f,[(0,0),(8,.11),(14,.9),(21,-.65),(31,.65),(39,-.36),
                            (47,.17),(54,-.09),(67,0)])
        keykick=phrase(f,[(0,0),(4,-.17),(12,1),(21,-.82),(30,.57),(39,-.38),
                             (49,.17),(60,-.066),(72,0)])
        quiver=sin(phase*7)*sin(pi*t)**.75*(1.1-t)
        glow=phrase(f,[(0,0),(5,.12),(8,1.12),(13,.74),(19,1),(28,.63),(46,.12),(62,0)])
        spin=turns(f,[(0,0,3.63),(6,.396,4.12),(20,1.341,3.85),(36,2.236,2.76),
                          (50,2.77,1.62),(62,2.967,.29),(66,2.975,.10),(72,3,.5)])
        orbit=turns(f,[(0,0,3.74),(8,.55,4.24),(24,1.67,3.82),(48,2.751,1.1),(72,3,.5)])
        flow=turns(f,[(0,0,1.85),(10,.328,1.93),(23,.681,1.33),(44,.993,.35),
                          (51,1.028,0),(63,.994,-.04),(72,1,.053)])
        blink=phrase(f,[(0,0),(5,.39),(9,.94),(15,.41),(26,.09),(38,0)])
    elif clip=='Reload':
        # Wind-up key answers the eight creases in the actual sound. The
        # last ticket clears the rim before the brief silence and closure.
        hatch=phrase(f,[(0,0),(BEAT["open"],0),(10,12),(15,65),(21,48),(30,57),
                         (44,54),(52,61),(57,49),(62,9),(SEAL,0),(67,8.9),(71,0),(84,0)])
        gather=phrase(f,[(0,0),(6,.09),(14,.66),(20,1),(28,.96),(36,.79),
                         (46,.46),(55,.18),(62,0),(66,.06),(77,0)])
        keywind=phrase(f,[(0,0),(6,-34),(12,88),(22,178),(30,242),(41,372),
                          (52,521),(60,646),(65,753),(71,702),(78,726),(84,720)])
        keywind+=sum(6*bellcurve(f,k,1.0) for k in FOLDS)*sin(pi*t)
        snap=phrase(f,[(0,0),(6,-.19),(15,.17),(22,-.05),(38,0),(60,-.04),
                       (SEAL,.31),(69,-.135),(76,.045),(84,0)])
        wake=phrase(f,[(0,0),(7,-.14),(17,.15),(29,-.04),(42,.04),
                       (57,-.08),(66,.35),(74,-.10),(84,0)])
        settle=phrase(f,[(0,0),(7,.39),(17,-.46),(28,.23),(40,-.11),
                         (53,.08),(SEAL,-.39),(72,.11),(84,0)])
        crest=phrase(f,[(0,0),(8,-.13),(22,.044),(52,.055),(61,-.12),
                        (65,.23),(75,-.038),(84,0)])
        quiver=.13*sin(phase*5)*sin(pi*t)+.28*sin(phase*8)*bellcurve(f,SEAL,6)*sin(pi*t)
        glow=phrase(f,[(0,0),(6,.22),(19,.31),(40,.47),(56,.59),(63,.08),
                       (SEAL,.86),(69,.23),(BEAT["glint"],.48),(81,0)])
        blink=phrase(f,[(0,0),(6,.46),(12,0),(57,0),(63,.91),(70,0)])
        spin=turns(f,[(0,0,.5),(9,.068,.12),(26,.265,1.31),(48,1.044,2.67),
                      (62,1.698,2.03),(73,1.964,.43),(79,1.974,.10),(84,2,.5)])
        orbit=turns(f,[(0,0,.5),(18,.159,.44),(51,.622,.98),(71,.914,.45),(84,1,.5)])
        flow=turns(f,[(0,0,.05),(8,-.088,-.46),(17,-.074,.63),(34,.298,1.74),
                      (52,.836,1.25),(SEAL,1.016,.21),(73,.989,-.11),(84,1,.053)])
    else:  # The release-free path out of a held Charge.
        load=phrase(f,[(0,1),(9,.41),(18,0)])
        wake=phrase(f,[(0,0),(8,.32),(15,-.43),(24,.178),(33,0)])
        snap=phrase(f,[(0,0),(10,-.16),(18,.11),(26,-.036),(36,0)])
        crest=phrase(f,[(0,0),(10,.45),(17,-.24),(23,.13),(30,-.05),(35,0)])
        keykick=phrase(f,[(0,0),(11,.65),(18,-.42),(26,.13),(36,0)])
        settle=phrase(f,[(0,0),(8,.34),(18,-.23),(27,.087),(36,0)])
        quiver=.29*sin(phase*3)*sin(pi*t)
        spin=turns(f,[(0,0,3.63),(10,.548,2.72),(18,.842,1.50),(28,.987,.17),
                          (32,.98,-.05),(36,1,.5)])
        orbit=turns(f,[(0,0,3.74),(13,.625,1.91),(28,.954,.49),(36,1,.5)])
        flow=turns(f,[(0,0,1.85),(9,.143,0),(21,-.035,-.10),(27,-.021,.23),(36,0,.053)])
    return dict(idle=idle,load=load,snap=snap,wake=wake,crest=crest,settle=settle,
                keykick=keykick,quiver=quiver,glow=glow,blink=blink,spin=spin,
                orbit=orbit,flow=flow,drift=drift,phase=phase,hatch=hatch,gather=gather,keywind=keywind)

def choreography(clip,f):
    q=score(clip,f)
    phase=q['phase']
    idle,load,snap,wake,crest,settle,keykick,quiv,glow=[q[k] for k in
             ('idle','load','snap','wake','crest','settle','keykick','quiver','glow')]
    pose={}
    def put(b,loc=O,rot=None,sc=1.):
        scale=(sc,sc,sc) if isinstance(sc,(int,float)) else (sc[0],sc[2],sc[1])
        pose[b]=(tuple(point(loc)),tuple(rot) if rot is not None else (1.,0.,0.,0.),scale)
    # The operator's palm is the pivot. Most of the follow-through is downstream,
    # leaving the glove with only a few millimetres of translation to absorb.
    shift=Y*(1.65*q['drift']+4.0*load+6.3*snap+1.9*wake)+Z*(10.6*snap-3.4*load+.84*idle)
    shift+=X*(2.05*settle+.74*idle)
    put('Carriage',shift,degrees(X,.25*idle-.66*load+1.52*snap+.22*wake) @
        degrees(Y,.16*idle+.48*settle+.12*quiv) @ degrees(Z,.22*idle+.52*load-.98*wake))
    # Most of the movement happens beyond the saddle. The collar is still,
    # the twelve leaves breathe, and the crown whips around after each beat.
    bend=-2.6*load+5.75*crest-2.35*settle+.39*idle
    twist=11*load-13*settle+2.2*quiv+2.0*idle
    bell_shift=F*(-12.7*load+11.2*crest-5.4*wake)
    bell_q=Q(X,radians(bend)) @ Q(F,radians(twist))
    put('Bell',bell_shift,degrees(X,bend) @ degrees(F,twist))
    flare=1-.14*load+.316*crest+.018*quiv
    put('Bloom',sc=(flare,flare,1-.063*load+.045*crest))
    close=phrase(f,[(0,0),(7,.014),(22,.026),(54,.07),(61,.09),(SEAL,-.15),
                    (67,.037),(72,-.018),(80,0)]) if clip=="Reload" else 0
    put('Eclipse',F*(39*load+34*crest+35*close),degrees(F,-6.5*idle+12.4*settle+24*load),
        1+.174*load+.21*crest+.016*idle+close)
    put('Breath',F*(4.4*glow),degrees(F,7*idle+39*wake+41*load),
        1+.105*glow+.051*load+.027*idle)
    put('Marquee',Z*(1.38*glow-.5*load),sc=(.65+.306*load+.34*glow+.13*idle,1,1))
    hinge=q['hatch']
    # A slight portward cant keeps the brass cover beside the gripping hand.
    put('Hatch',-X*(16*ease(hinge/58)),degrees(Z,13*ease(hinge/58)) @ degrees(X,-hinge))
    fill=q['gather']
    put('Gather',-Y*(57*fill),sc=(1-.119*fill,1-.468*fill,1))
    put('Key',Y*(3.6*load+2.6*snap),degrees(Y,252*load-76*keykick+11*quiv+q['keywind']) @
        degrees(X,3.65*settle+.95*idle))
    for sign,side in [(-1,'L'),(1,'R')]:
        for i in range(2):
            rot=q['spin']+(.011*quiv+.041*settle-.044*load+.037*wake)*(-1 if i else 1)
            put('Fan_'+side+str(i+1),rot=orient(X,sign*tau*rot))
        for j in 'AB':
            eye=clamp(q['blink']+.32*load)
            put('Laugh_'+side+j,Y*(2.2*eye),sc=(1+.053*eye,1-.82*eye,1))
        put('Bow_'+side,rot=degrees(X,sign*(3.4*idle+19*settle+7*load)) @
            degrees(Z,sign*(3.45*idle+22*wake+6.2*quiv)),sc=1+.13*glow+.065*load)
    # Counter-rotating eddies inside the jar never leave the curved glass surface.
    for layer,count in enumerate((3,2,1)):
        for j in range(count):
            p=layer*1.92+j*2.42
            cycles=[(1,-1,1),(-1,1),(1,)][layer][j]
            a=q['flow']*tau*cycles+sin(p)*.23*load+sin(1.13+p)*.27*wake+.11*quiv
            loc=Z*(3.6*sin(p)*snap+1.9*cos(p)*load+.9*idle)
            loc+=Y*(1.2*idle+2*crest+1.2*sin(p)*quiv)
            put('Drum_%d_%d'%(layer+1,j+1),loc,orient(Z,a))
    for i,(name,n,z,a) in enumerate(TUMBLE):
        # Ticket corners pitch through the surrounding flakes as they rotate.
        k=i*2.41
        spin=q['flow']*tau*(-1 if i%3==0 else 1)
        angle=spin+(.13+.19*cos(k))*load+.23*sin(k)*snap+.055*idle
        centre=V((0,355,z))
        p=BONES[name][0]
        travel=Q(Z,angle)@(p-centre)
        l=centre+travel-p+Z*(3.6*sin(k)*wake+2.3*cos(k)*load)+n*(-3.2*abs(crest))
        put(name,l,orient(Z,angle) @ orient(n,spin*2+.66*load+sin(k)*.91*settle+.14*idle) @
            degrees(Z.cross(n),15*quiv+11*load*sin(k)+19*crest*cos(k)))
    for j,(name,light,t,up,n) in enumerate(CRYSTALS):
        lag=.71*abs(j-2)
        delayed=score(clip,max(0,f-lag*2))['crest'] if 0<f<TAKE[clip] else crest
        swing=(j-2)*.52
        put(name,rot=degrees(t,21*load-26.8*delayed+10*settle-2.6*idle+3.9*quiv*sin(2.1*j)) @
            degrees(n,swing*(9*load-15*crest+4.2*settle)),sc=1+.115*load+.18*delayed)
        # A ripple of physical light crosses the crystal tips and reverses on recovery.
        gliss=.21*bellcurve(f,16+j*9,5)*sin(phase*.5) if clip=='Idle' else 0
        shine=.878+.32*load+.35*glow+.18*delayed+.093*idle+.07*quiv*cos(j*2)+gliss
        put(light,sc=max(.77,shine))
    for i,(name,a,k,rest) in enumerate(ORBITS):
        phi=a+q['orbit']*tau*(1 if k==0 else -1)
        pos=orbit_point(phi,k)
        put(name,pos-rest,orient(F,(phi-a)*(2 if i%2 else -1)) @
            orient(OU,.79*(sin(2*phi)-sin(2*a))+.42*crest),1+.39*glow+.36*load)
    celebration(clip,f,put)
    ribbon_ballet(clip,f,put,bell_shift,bell_q)
    sunwheels(clip,f,put,q,bell_shift,bell_q)
    return pose

def as_blender(q):
    """Change the basis of a quaternion authored in +Y-up coordinates."""
    return Q((q.w,q.x,-q.z,q.y))

def ribbon_ballet(clip,f,put,bell_shift,bell_q):
    """Animate the cross sections down a helix with a travelling phase delay."""
    full=clip=='Finale'
    inlet=clip=='Reload'
    for stripe in range(3):
        if inlet:
            start=FIRST-1+stripe*6
            life=38-stripe*2
        elif full:
            start=(6,12,19)[stripe]
            life=(42,45,47)[stripe]
        elif clip=='Burst' and stripe<2:
            start=3+stripe*2
            life=22
        else:
            start=999
            life=1
        local=(f-start)/life
        run=REFILL[stripe*6:stripe*6+6]
        if not 0<=local<=1:
            for name,i,a,p in run: put(name,sc=.001)
            continue
        offset=stripe*tau/3+.27
        def curve(s):
            if inlet:
                # The three paths wrap around a leaning column over the hopper.
                # Move behind the raised cover before crossing the turquoise rim.
                mid=spline([V((-228,427,193)),V((-218,298,208)),V((-159,121,187)),
                            V((-35,45,137)),V((-10,33,73)),V((0,-19,18))],s)
                a=offset+tau*(1.09*s+.06*sin(pi*s))
                width=(180+25*sin(pi*s))*(1-s)**1.06+6
                return SEAT+mid+V((width*cos(a),.13*width*cos(a*2),width*.63*sin(a)))
            a=offset+(1 if stripe!=1 else -1)*(3.92*s+.40*sin(pi*s))
            radius=34+(520 if full else 294)*(1-(1-s)**1.45)
            along=(705 if full else 428)*(1-(1-s)**1.35)
            lift=(166 if full else 83)*sin(pi*s)-104*s*s
            dest=EXIT+F*(along+12)+radial(a)*radius+H*lift
            dest=BASE+bell_shift+bell_q@(dest-BASE)
            # A brush past the floor turns the silk back up at the bottom.
            if dest.y<42: dest.y=42+(42-dest.y)*.22
            return dest
        prev=None
        for j,(name,i,a,p) in enumerate(run):
            trail=j/5
            s=clamp((local-.36*trail)/.64)
            surface=curve(s)
            ahead=curve(min(1,s+.004))
            behind=curve(max(0,s-.004))
            along=(behind-ahead).normalized()
            guide=(X if inlet else H) if prev is None else prev
            across,deep=ortho(along,guide if abs(guide.dot(along))<.966 else Z)
            prev=across
            roll=1.6*pi*s+stripe*1.13+.52*sin(6.22*s+stripe)+1.3*trail
            wide=across*cos(roll)+deep*sin(roll)
            q=Matrix((wide,along.cross(wide),along)).transposed().to_quaternion()
            # The tips taper into a fine line, while the nearby paper stays broad.
            w=ease(s/.098)*(1-ease((s-.78)/.22))
            w*=1.77 if full else 1.60 if inlet else 1.42
            # Set the tangential scale from the derivative of this part of the
            # curve. Its rest spacing is 50 mm. No frame-to-frame simulation.
            tangent_scale=clamp((ahead-behind).length/.008*.36/.64/5/50,.05,3.25)
            width=max(.001,w)
            put(name,surface-p,as_blender(q),(width,width,max(.001,tangent_scale*min(w,1))))

def celebration(clip,f,put):
    full=clip=='Finale'
    release=CUES.get(clip,999)
    for i,b in enumerate(FLIGHT):
        # Three bursts with distinct speeds, radii and spin senses. Do not move
        # the first release. All the extra staging happens after the original cue.
        wave=0 if i<17 else 1 if i<33 else 2
        start=release+((0,8,18)[wave]+(i%4) if full else i%5)
        life=(34+(i*7)%10 if full else 16+(i*3)%7)
        t=(f-start)/life
        if not 0<=t<1 or (not full and i>=24):
            put(b['name'],sc=.001)
            continue
        a=b['a']
        u=1-(1-t)**1.69
        theta=a+b['twirl']*(1.49*u+.30*sin(t*pi))*(1 if (i+wave)%3 else -1)
        size=(710,594,693)[wave] if full else 403
        radius=37+17*(i%3)+b['spread']*size*(1-(1-t)**1.8)
        travel=(1187,786,1020)[wave] if full else 681
        depth=travel*b['speed']*(.60*u+.40*t)
        fall=(425 if full else 192)
        rise=fall*(b['lift']*1.56*t-1.46*t*t)
        # A small number of slower, high arcs rain back around the shoulder.
        if i%3==0 or (full and i%5==2):
            # This skirt of paper passes the silhouette before unwinding. It is
            # especially important when looking over the arch from behind.
            out=ease(t/(.21 if full else .25))
            theta=a+(1 if i%2==0 else -1)*(2.14*t+.34*sin(pi*t))
            radius=48+out*((430 if full else 352)+100*b['spread'])+t*(225 if full else 125)
            depth=(147 if full else 101)*sin(t*pi)-out*(293 if full else 186)*t
            rise+=(160 if full else 88)*sin(t*pi)
        pos=EXIT+radial(theta)*radius+H*rise+F*(depth+12)
        if pos.y<44: pos.y=44+(44-pos.y)*.19
        amp=(.68+.32*ease(t/.12))*(1-.999*ease((t-.62)/.38))
        amp*=1.86 if full else 1.47
        rot=orient(F,a*.39+b['spin']*tau*t*1.31) @ orient(tangent(a),.24*sin(a)+tau*t*b['twirl']) @ \
            orient(radial(a),.89*sin(t*tau+i))
        w=max(amp,.001)
        put(b['name'],pos-b['rest'],rot,(w,w,w*(1+.62*sin(pi*t))) if b['stream'] else w)

def sunwheels(clip,f,put,cue,bell_shift,bell_q):
    """Two counter-rotating constellations. Their held pose is shared by
    Charge's last frame, Finale's first frame and Recover's first frame."""
    for k,name in enumerate(('Pinwheel','Afterglow')):
        p=BONES[name][0]
        if clip=='Idle':
            put(name,sc=.001)
            continue
        sign=1 if k==0 else -1
        if clip=='Reload':
            amp=phrase(f,[(0,0),(7,0),(16,.84),(22,1.08),(33,.86),(45,.94),
                          (54,.39),(60,0),(84,0)])
            if amp<.005:
                put(name,sc=.001)
                continue
            t=clamp((f-7)/53)
            centre=SEAT+V((-183+101*t,302-181*t+56*k,167-47*t))
            centre+=V((20*sin(t*tau),25*cos(t*tau),14*sin(t*tau+.5)))
            n=V((-.4,.86,.31)).normalized()
            world=F.rotation_difference(n) @ Q(F,sign*tau*(t*1.47+.1*k))
            loc=BASE+bell_q.inverted()@(centre-BASE-bell_shift)
            put(name,loc-p,as_blender(bell_q.inverted()@world),amp*(2.38-.36*k))
            continue
        large=314 if not k else 243
        depth0=63+43*k
        if clip=='Charge':
            t=f/60
            radius=large*phrase(f,[(0,0),(5,0),(17,.61),(27,.46),(46,1.08),(54,.94),(60,1)])
            depth=depth0-34*(1-t)
            spin=turns(f,[(0,0,.12),(27,.31,1.16),(43,.88,2.78),(60,2,4.27)])
            tilt=(11+4*k)*ease(t)
        elif clip=='Recover':
            t=f/36
            radius=large*phrase(f,[(0,1),(6,1.13),(13,.72),(19,.91),(27,.29),(32,0),(36,0)])
            depth=depth0+41*sin(t*pi)
            spin=turns(f,[(0,0,4.27),(10,.49,1.2),(20,.51,-1.4),(36,0,-.4)])
            tilt=(11+4*k)*(1-t)
        elif clip=='Burst':
            if f<3 or f>=24:
                put(name,sc=.001)
                continue
            t=(f-3)/21
            radius=phrase(f,[(3,124),(7,430),(11,482),(17,235),(23,0)])*(1-.15*k)
            depth=43+188*t+18*k
            spin=.70*t
            tilt=(4+10*k)*sin(pi*t)
        else:
            t=f/72
            radius=phrase(f,[(0,large),(5,large*.60),(10,438-k*72),(17,526-k*75),
                             (25,308+k*74),(33,459-k*66),(46,232-k*51),(56,0),(72,0)])
            depth=depth0+120*sin(1.49*t*pi)+33*k*sin(t*4*pi)
            spin=turns(f,[(0,0,4.27),(10,.59,2.63),(30,1.36,1.82),(55,1.97,.53),(72,2,0)])
            tilt=(11+4*k)*cos(3.7*t*pi)
        if radius<1:
            put(name,sc=.001)
            continue
        spin=spin*(1 if k==0 else .5)
        rotation=Q(X,radians(tilt*sign)) @ Q(F,sign*tau*spin)
        put(name,PORTAL+F*depth-p,as_blender(rotation),max(.001,radius/76))

# ——— Blender authoring and export —————————————————————————————————————————
MAT={}
COLS={}
def collection(name):
    if name not in COLS:
        c=bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
        COLS[name]=c
    return COLS[name]
def finishes():
    for key,(name,metal,rough,emit,strength,alpha,double) in SURFACES.items():
        m=bpy.data.materials.new(name)
        if m.node_tree is None: m.use_nodes=True
        m.use_backface_culling=not double
        m.diffuse_color=(*rgb({BRASS:GOLD,LAC:GRAPE,SAT:CREAM,RUB:VELVET,PAP:ROSE,
                             GEM:'497FFE',GLS:'B0E8FF'}.get(key,emit or CREAM)),alpha)
        tree=m.node_tree
        bs=tree.nodes.get('Principled BSDF')
        bs.inputs['Metallic'].default_value=metal
        bs.inputs['Roughness'].default_value=rough
        bs.inputs['Base Color'].default_value=(1.,1.,1.,1.)
        bs.inputs['Alpha'].default_value=alpha
        if alpha<1:
            m.surface_render_method='BLENDED'
            if hasattr(m,'use_transparency_overlap'): m.use_transparency_overlap=False
        vc=tree.nodes.new('ShaderNodeVertexColor')
        vc.layer_name='Livery'
        vc.name='Festival dyes'
        vc.label='Livery  /  linear RGB'
        vc.location=(bs.location.x-260,bs.location.y+22)
        tree.links.new(vc.outputs['Color'],bs.inputs['Base Color'])
        if emit:
            bs.inputs['Emission Color'].default_value=(*rgb(emit),1)
            bs.inputs['Emission Strength'].default_value=strength
        MAT[key]=m

def mount():
    stage=collection('00 | Stage and contacts')
    parent=bpy.data.objects.new('CurtainCall',None)
    stage.objects.link(parent)
    parent.empty_display_type='PLAIN_AXES'
    parent.empty_display_size=.057
    parent['collection']='06'
    parent['choreography']='Extreme'
    parent['description']='Curtain Call | hand-carried party vacuum'
    parent['units']='m'
    parent['forward']='-Z'
    parent['up']='+Y'
    parent['fps']=60
    parent['burst_release_seconds']=.05
    parent['finale_release_seconds']=.1
    parent['reload_first_ticket_seconds']=FIRST/FPS
    parent['reload_lid_contact_seconds']=SEAL/FPS
    ar=bpy.data.armatures.new('Curtain Call | mechanisms')
    rig=bpy.data.objects.new('StageRig',ar)
    stage.objects.link(rig)
    rig.parent=parent
    ar.display_type='STICK'
    rig.show_in_front=False
    ar.show_names=False
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for name,(p,above,group,size) in BONES.items():
        b=ar.edit_bones.new(name)
        b.head=point(p)
        b.tail=b.head+V((0,size*.001,0))
        b.roll=0.
        if above: b.parent=ar.edit_bones[above]
        b.use_connect=False
        b.use_deform=True
    bpy.ops.object.mode_set(mode='OBJECT')
    groups={}
    for name,(p,above,group,size) in BONES.items():
        if group not in groups:
            groups[group]=ar.collections.new(group)
        groups[group].assign(ar.bones[name])
        rig.pose.bones[name].rotation_mode='QUATERNION'
    # Never parent the emission marker to a scaling control. The attachment
    # therefore has an orthonormal basis even at maximum bloom.
    for name,bone,p,angle,meaning in [
        ('Grip','Carriage',GRIP,0,'Right overhand centre / 43 mm saddle radius'),
        ('Support','Carriage',SUPPORT,0,'Left palm / underside of the ivory running board'),
        ('PaperOrigin','Bell',EXIT,PITCH,'Paper only / local -Z follows flower axis')]:
        marker=bpy.data.objects.new(name,None)
        stage.objects.link(marker)
        marker.parent=rig
        marker.parent_type='BONE'
        marker.parent_bone=bone
        marker.rotation_mode='QUATERNION'
        marker.location=point(p)-ar.bones[bone].tail_local
        marker.rotation_quaternion=orient(X,angle)
        marker.empty_display_type='ARROWS'
        marker.empty_display_size=.033
        marker['role']=meaning
    return parent,rig

def keyset(channels,bone,prop,values):
    """Remove redundant flat spans without erasing the release edges."""
    if prop=='rotation_quaternion':
        for i in range(1,len(values)):
            if sum(a*b for a,b in zip(values[i-1],values[i]))<0:
                values[i]=tuple(-x for x in values[i])
    # Always retain the endpoints of the authored properties. Blender's exporter
    # will reduce the redundant channels of the baked armature on its own.
    # All components of a TRS property share time samples. This also preserves
    # quaternion sign continuity when an otherwise stationary axis turns over.
    samples=[0]
    for i in range(1,len(values)-1):
        if any(abs(a-b)>1e-8 or abs(b-c)>1e-8 for a,b,c in zip(values[i-1],values[i],values[i+1])):
            samples.append(i)
    samples.append(len(values)-1)
    for j in range(len(values[0])):
        pts=[(i,values[i][j]) for i in samples]
        curve=channels.fcurves.new('pose.bones["'+bone+'"].'+prop,index=j,group_name=bone)
        curve.keyframe_points.add(len(pts))
        curve.keyframe_points.foreach_set('co',[val0 for pt in pts for val0 in pt])
        for pt in curve.keyframe_points: pt.interpolation='LINEAR'
        curve.update()

def stage_actions(rig,sc):
    anim=rig.animation_data_create()
    score_data={}
    active=defaultdict(set)
    for name,n in TAKE.items():
        allframes=[choreography(name,f) for f in range(n+1)]
        score_data[name]=allframes
        for pose in allframes:
            for bone,xform in pose.items():
                for i,(value,default) in enumerate(zip(xform,((0,0,0),(1,0,0,0),(1,1,1)))):
                    if any(abs(x-y)>1e-7 for x,y in zip(value,default)):
                        active[bone].add(i)
    for name,n in TAKE.items():
        action=bpy.data.actions.new(name)
        action.use_fake_user=True
        slot=action.slots.new('OBJECT',rig.name)
        strip=action.layers.new('Performance').strips.new(type='KEYFRAME')
        channels=strip.channelbags.new(slot)
        for bone in BONES:
            for i,prop in enumerate(('location','rotation_quaternion','scale')):
                if i not in active[bone]: continue
                keyset(channels,bone,prop,[f[bone][i] for f in score_data[name]])
        action.use_frame_range=True
        action.frame_start=0
        action.frame_end=n
        action.use_cyclic=name=='Idle'
        action['duration_frames']=n
        action['frame_rate']=FPS
        if name in CUES:
            action['paper_release_frame']=CUES[name]
            action.pose_markers.new('Paper release').frame=CUES[name]
        if name=='Finale':
            for number,at in enumerate(MUSIC['cues']['finale']['wave_frames'][1:],2):
                action.pose_markers.new('Wave '+str(number)).frame=at
                action['wave_'+str(number)+'_frame']=at
                sc.timeline_markers.new('Wave '+str(number),frame=START['Finale']+at)
        if name=='Reload':
            for beat,at in [('Open',BEAT["open"]),('First returning ticket',FIRST),
                            ('Lid lands',SEAL),('Crystal glint',BEAT["glint"])]:
                action.pose_markers.new(beat).frame=at
            action['refill_start_frame']=FIRST
            action['lid_contact_frame']=SEAL
    # Each sound strip follows its action on the same 60 fps clock.
    # Repeated strips have linked actions and export as just six clips.
    seq=sc.sequence_editor_create()
    for lane,(start,name,cue) in enumerate(SHOW):
        action=bpy.data.actions[name]
        track=anim.nla_tracks.new()
        title=cue.replace('_',' ').title() if cue else name
        track.name=f'{start:03d} | {title}'
        strip=track.strips.new(title,start,action)
        strip.action_slot=action.slots[0]
        strip.name=name
        strip.extrapolation='HOLD_FORWARD'
        strip.blend_type='REPLACE'
        strip.use_auto_blend=False
        strip.blend_in=strip.blend_out=0
        sc.timeline_markers.new(title,frame=start)
        if name in CUES:
            sc.timeline_markers.new('Paper / '+title,frame=start+CUES[name])
        if not cue:
            continue
        wav=OUT/"audio"/(cue+".wav")
        entry=MUSIC['cues'][cue]
        if entry['action']!=name or entry['frames']!=TAKE[name] or hashlib.sha256(wav.read_bytes()).hexdigest()!=entry['sha256']:
            raise ValueError(f'The {cue} cue and animation do not agree')
        with wave.open(str(wav),'rb') as pcm:
            if pcm.getnframes()*FPS!=pcm.getframerate()*entry["audio_frames"]:
                raise ValueError(f'The {cue} audio duration differs from its declared tail')
        sound=seq.strips.new_sound('04 | '+title,str(wav),channel=lane,frame_start=start)
        if abs(sound.frame_final_start-start)>.001:
            raise RuntimeError("Shifted sound strip "+title)
        sound.volume=.75
        sound.show_waveform=True
    sc.sync_mode='FRAME_DROP'
    bpy.ops.file.pack_all()
    for source in bpy.data.sounds:
        if source.packed_file is None:
            raise RuntimeError('Cannot pack '+source.name)
        wave_name=Path(source.filepath).name
        if hashlib.sha256(source.packed_file.data).hexdigest()!=MUSIC['cues'][Path(wave_name).stem]['sha256']:
            raise RuntimeError("Unexpected packed sound "+wave_name)
        source.filepath='//audio/'+wave_name
    sc['audio_bank']='04 | Rift Tear EX / Long Echo'
    sc['embedded_audio']=len(bpy.data.sounds)
    anim.action=None
    anim.use_nla=True
    sc.frame_start=0
    sc.timeline_markers.new('First ticket',frame=START['Reload']+FIRST)
    sc.timeline_markers.new('Lid lands',frame=START['Reload']+SEAL)
    sc.frame_end=max(t+MUSIC['cues'][key]['audio_frames'] for t,clip,key in SHOW if key)
    sc.frame_set(START['Charge'])

def camera(name,eye,aim,points,padding):
    """Compose each inspection camera analytically from the mesh envelope."""
    cam=bpy.data.cameras.new(name)
    cam.type='PERSP'
    cam.sensor_fit='HORIZONTAL'
    cam.sensor_width=36
    cam.clip_start=.012
    cam.clip_end=65.
    ob=bpy.data.objects.new(name,cam)
    collection('10 | Inspection cameras • Blender only').objects.link(ob)
    ob.location=point(eye)
    ob.rotation_mode='QUATERNION'
    ob.rotation_quaternion=(point(aim)-ob.location).to_track_quat('-Z','Y')
    inverse=ob.rotation_quaternion.inverted()
    proj=[inverse@(p-ob.location) for p in points]
    xs=[-p.x/p.z for p in proj]
    ys=[-p.y/p.z for p in proj]
    span=max(max(xs)-min(xs),(max(ys)-min(ys))*16/9)*padding
    cam.lens=cam.sensor_width/span
    cam.shift_x=(min(xs)+max(xs))/(2*span)
    cam.shift_y=(min(ys)+max(ys))/(2*span)
    cam.display_size=.095
    cam.passepartout_alpha=.93
    return ob

def setup_studio(sc):
    focus=(0,396,-195)
    points=[p for m in PARTS if m.batch!='Flight' for p in m.vert]
    sc.camera=camera('Studio | three-quarter flower',(-2350,865,-2570),focus,points,1.13)
    camera('First person | over the left shoulder',(-592,914,852),(0,374,-95),points,1.105)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type!='VIEW_3D': continue
            space=area.spaces.active
            space.clip_start=.005
            space.clip_end=120
            space.overlay.show_overlays=False
            space.shading.type='SOLID'
            space.shading.color_type='VERTEX'
            space.shading.light='STUDIO'
            space.shading.show_cavity=True
            space.shading.cavity_type='WORLD'
            space.shading.curvature_ridge_factor=1.1
            space.shading.show_specular_highlight=True
            view=space.region_3d
            view.view_location=point(focus)
            view.view_distance=2.14
            view.view_rotation=sc.camera.rotation_quaternion
            view.view_perspective='CAMERA'
            view.view_camera_zoom=7
def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc=bpy.context.scene
    sc.name='06 | Curtain Call'
    sc.unit_settings.system='METRIC'
    sc.unit_settings.scale_length=1.0
    sc.unit_settings.length_unit='METERS'
    sc.render.fps=FPS
    sc.render.fps_base=1
    sc.render.resolution_x=1920
    sc.render.resolution_y=1080
    sc.render.resolution_percentage=100
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    return sc


def rounded_xyz(v):
    return [round(k,7) for k in v]
def world_contacts(doc):
    nodes=doc.get('nodes',[])
    parents={i:k for k,n in enumerate(nodes) for i in n.get('children',[])}
    def at(i):
        node=nodes[i]
        if 'matrix' in node:
            v=node['matrix']
            mat=Matrix([v[j:j+4] for j in range(0,16,4)]).transposed()
        else:
            q=node.get('rotation',[0,0,0,1])
            mat=Matrix.LocRotScale(V(node.get('translation',[0,0,0])),Q((q[3],q[0],q[1],q[2])),
                                  V(node.get('scale',[1,1,1])))
        return at(parents[i])@mat if i in parents else mat
    data={}
    for i,n in enumerate(nodes):
        if n.get('name') not in ('Grip','Support','PaperOrigin'): continue
        mat=at(i)
        data[n['name']]={'position_m':rounded_xyz(mat.translation),
                         'forward':rounded_xyz(mat.to_3x3()@(-Z)),
                         'up':rounded_xyz(mat.to_3x3()@Y),
                         'joint':nodes[parents[i]].get('name','') if i in parents else None}
    return data

def manifest():
    # Source the budget from the actual exported accessor counts, including the
    # vertex splits at sharp normals and at material boundaries. No scene playback.
    with GLB.open('rb') as fp:
        header=fp.read(20)
        size=struct.unpack_from('<I',header,12)[0]
        doc=json.loads(fp.read(size))
    acc=doc['accessors']
    meshes={}
    for me in doc['meshes']:
        prim=me['primitives']
        coords={p['attributes']['POSITION'] for p in prim}
        meshes[me['name']]=dict(primitives=len(prim),triangles=sum(acc[p['indices']]['count']//3 for p in prim),
                      vertex_records=sum(acc[i]['count'] for i in coords),
                      finishes=[doc['materials'][p['material']]['name'] for p in prim])
    takes={}
    for anim in doc.get('animations',[]):
        targets={(c['target']['node'],c['target']['path']) for c in anim['channels']}
        if len(targets)!=len(anim['channels']):
            raise ValueError('Repeated target in '+anim['name'])
        tim=[acc[s['input']] for s in anim['samplers']]
        a=min(k['min'][0] for k in tim)
        b=max(k['max'][0] for k in tim)
        name=anim['name']
        if name in takes or abs(a)>.00001 or abs(b-TAKE[name]/FPS)>.00001:
            raise ValueError('Unexpected action or clip timing in '+name)
        item=dict(seconds=round(b-a,6),intervals_60fps=round((b-a)*FPS),start_seconds=round(a,6),
                  channels=len(anim['channels']),longest_sampler=max(k['count'] for k in tim))
        if name in CUES: item.update(paper_frame=CUES[name],paper_seconds=CUES[name]/FPS)
        if name=='Reload': item.update(first_returning_ticket_frame=FIRST,lid_contact_frame=SEAL)
        if name=='Finale': item.update(wave_frames=MUSIC['cues']['finale']['wave_frames'])
        takes[name]=item
    if set(takes)!=set(TAKE):
        raise ValueError('Missing action in the GLB')
    coords=[(v.x,v.z,-v.y) for m in PARTS if m.batch!='Flight' for v in m.vert]
    lo=[min(row[j] for row in coords) for j in range(3)]
    hi=[max(row[j] for row in coords) for j in range(3)]
    data=dict(title='Curtain Call',collection='06',generator=doc['asset']['generator'],
        blender=bpy.app.version_string,units='metre',forward='-Z',up='+Y',fps=FPS,
        rest_min_m=rounded_xyz(lo),rest_max_m=rounded_xyz(hi),size_xyz_m=rounded_xyz(V(hi)-V(lo)),
        anchors=world_contacts(doc),clips=takes,blend_strip_starts=START,
        blend_timeline=SHOW,packed_sources=[s.name for s in bpy.data.sounds if s.packed_file],
        sound='04 | Rift Tear EX / Long Echo',reload_markers=BEAT,
        editable_meshes=len(PARTS),mesh_batches=meshes,
        source_triangles={p.name:sum(len(f)-2 for f in p.faces) for p in PARTS},
        triangles=sum(m['triangles'] for m in meshes.values()),
        vertex_records=sum(m['vertex_records'] for m in meshes.values()),
        primitives=sum(m['primitives'] for m in meshes.values()),
        materials=len(doc.get('materials',[])),skins=len(doc.get('skins',[])),
        joints=[len(s['joints']) for s in doc.get('skins',[])],
        nodes=len(doc['nodes']),image_count=len(doc.get('images',[])),camera_count=len(doc.get('cameras',[])),
        extensions=doc.get('extensionsUsed',[]),
        glb_bytes=GLB.stat().st_size,blend_bytes=BLEND.stat().st_size,
        choreography='Extreme',paper=dict(hopper=15*32+12*23+8*15+14,orbit=len(ORBITS),
                   burst=24*3+12*3+2,finale=len(FLIGHT)*3+len(REFILL)*3+3,reload=len(REFILL)*3+3,
                   articulated_streamers=3,streamer_sections=6,finale_cues=[6,14,24],
                   streamers_in_finale=sum(bool(b['stream']) for b in FLIGHT)+3))
    (OUT/'metrics.json').write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
    print('EXPORT METRICS',json.dumps(data,ensure_ascii=True),flush=True)
    return data

GUIDE="""CURTAIN CALL  /  COLLECTION 06  /  EXTREME
=================================

An original wind-up theatre vacuum that throws coloured paper. One metre per Blender unit.
Blender +Y is forward, +Z is up. The GLB uses Godot -Z forward, +Y up, +X right.
The root stays at the floor beneath the carriage. Units and rotation are baked into the meshes.

ANIMATION
The six actions share StageRig and use 60 frames per second. Each includes both endpoints.
The NLA has one named strip per track, positioned for editing on an overview timeline.
Clip times below are relative to the start of the action.

    Idle       0..120     2.00 s    cyclic, fans and paper orbits complete a revolution
    Burst      0..30      0.50 s    first paper +3  (0.05 s), 110 pieces including ribbons
    Charge     0..60      1.00 s    neutral to a held wind-up
    Finale     0..72      1.20 s    from charge, 195 pieces across three waves at +6, +14 and +24
    Recover    0..36      0.60 s    from held charge to idle, no release
    Reload     0..84      1.40 s    54 tickets and 3 silk ribbons travel back into the tank

RIFT TEAR EX  /  LONG ECHO  /  04
The file opens on the wind-up. Press Space in the 3D viewport to watch it with sound.
The seven sounds are packed into this file. The Sequencer shows the eight sound strips.
The synth echoes continue beyond each pose on independent tracks.\nThe separate GLB carries the animation. Pair it with the WAVs in Godot.
NLA overview at 60 fps
    0      Idle
    132    Burst 1              170    Burst 2            208    Burst 3
    267    Reload               282    First ticket       331    Ring closes
    432    Wind-up              492    Finale             498    Wave 1
    506    Wave 2               516    Wave 3            828    Last echo fades
    828    Second wind-up       888    Cancel             924    Neutral
Reload starts at neutral. First returning ticket +15 (0.25 s), lid contact +64 (1.067 s).
The lid rebounds once, then the crystals answer at +72.
The refill is visual only. The paper level returns to the full idle state at the end.
Charge flows directly into Finale. Recover is a separate cancel option from Charge.
Burst and Finale already settle to neutral. Hold the last Charge sample while waiting.
Only Idle should loop. The release timings are pose markers in Blender and numeric extras.
The flying paper is part of the skin. No event callback, script or particle system is required.

ATTACHMENTS
Grip is at the overhand centre of the 43 mm radius, ivory saddle.
Support is the underside contact for a left palm.
PaperOrigin follows the centre of the lip on Bell. Its local -Z follows the flower in Godot.
The contacts are bone-parented empty objects. Resolve them by name under the imported scene.
Keep the root scale uniform. The expanding flower is isolated from the attachment scale.

EDITING
The nine numbered mesh collections include distinct assemblies for the shell, fan rotors,
glass, folded paper, bow ties, inlaid light, flower skins and faceted crystals.
The fluted metal and the rim share a graduated two-bone envelope, keeping the collar seated.
The three ribbons use six consecutive joints each. Most other parts have rigid assignments.
The flight packets keep their offcuts together. Edit disconnected parts with Select Linked.
In Pose Mode use the bone collections to isolate the cabinet, turbines, bell or confetti.
Livery is a point colour attribute. The finishes use it for base colour in linear space.
The transparent jar is a single front-facing shell. In the solid modelling display it is
wire only so that the contents remain visible. For a shaded glass inspection, set the Bell jar
optical shell's Viewport Display to Textured, then use Material Preview.
The two inspection cameras are Blender-only. No lighting rig or baked images are needed.
The embedded Python text is a copy of the original authoring source, for reference.
Run only the external script in a clean background Blender process to regenerate the pair.
Rebuilding from the script replaces this pair and does not retain manual changes.

SCOPE
The GLB separates CC_Cabinet, CC_Glass and CC_Flight. The latter contains the release and
refill effects, so it can be hidden independently of the prop. The paper,
glints and crystal shimmer use ordinary transform animation. Emission is authored on the
material, with the exposed area animated geometrically. Bloom depends on the host scene.
Confetti paths are art-directed. Sheets can overlap in the hopper. No collision or simulation,
gameplay logic, external assets or linked libraries.
"""
def write_notes(data):
    fence=chr(96)*3
    lines=['# Curtain Call · 06','',fence+'text', GUIDE.strip(), fence, '',
           '## Export inventory','',
           f"{data['triangles']:,} triangles, {data['vertex_records']:,} vertex records and "
           f"{data['primitives']} glTF primitives across {len(data['mesh_batches'])} mesh batches. "
           f"One skin with {data['joints'][0]} joints. "
           f"The GLB is {data['glb_bytes']/1048576:.2f} MiB. "
           f"The source contains {data['editable_meshes']} editable mesh objects.",
           '', 'A primitive is one draw estimate for a single colour pass. '
           'Actual engine passes, culling and material handling can change that figure.',
           '', 'The model occupies ' + ' × '.join(f'{x:.3f}' for x in data['size_xyz_m'])+
           ' m in X, Y, Z at rest. This excludes outgoing paper.',
           '', '| Anchor | Rest position in metres, XYZ | Rest forward | Parent joint |',
           '| --- | --- | --- | --- |']
    for name in ('Grip','Support','PaperOrigin'):
        a=data['anchors'][name]
        xyz=', '.join(f'{v:.5f}' for v in a['position_m'])
        fwd=', '.join(f'{v:.5f}' for v in a['forward'])
        lines.append(f"| {name} | {xyz} | {fwd} | {a['joint']} |")
    lines.extend(['','The clip durations, coordinate transforms and surface counts in the accompanying '
                  'metrics come from the written GLB header. No rendering, playback or engine import was performed.',
                  '', '## Regeneration', '',
                  'Run this from the model folder alongside cues.json and the audio directory.',
                  '', fence+'powershell',
                  "& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' --background --factory-startup -t 2 -noaudio --python-exit-code 1 --python ./curtain_call.py -- .",
                  fence,''])
    (OUT/'README.md').write_text('\n'.join(lines),encoding='utf-8')

def main():
    sc=setup_scene()
    finishes()
    for maker in (carriage,wheels,fans,tail,sun_and_silk,drum,handle,throat,flower,crown,eclipse,airborne,topup):
        maker()
    parent,rig=mount()
    objects=[]
    for part in PARTS:
        ob=part.make(rig,collection(part.chapter))
        if part.batch=='Glass': ob.display_type='WIRE'
        objects.append(ob)
    stage_actions(rig,sc)
    setup_studio(sc)
    bpy.data.texts.new('START HERE | Curtain Call').write(GUIDE)
    bpy.data.texts.new('curtain_call.py').write(Path(__file__).read_text(encoding='utf-8-sig'))
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True,relative_remap=False,copy=True)
    # Packing below is transient, only for the GLB, and never saved into the .blend.
    # The action exporter visits every NLA reference, including audition
    # repeats. Keep one reference per action for a unique node / path pair.
    tracks=rig.animation_data.nla_tracks
    for track in list(tracks):
        strip=track.strips[0]
        if strip.frame_start!=START[strip.action.name]:
            tracks.remove(track)
        else:
            strip.extrapolation='NOTHING'
    for ob in objects: bpy.data.objects.remove(ob,do_unlink=True)
    for name in ('Cabinet','Glass','Flight'):
        batch=Part('CC_'+name,register=False)
        for part in PARTS:
            if part.batch==name or (name=='Cabinet' and part.batch=='Flower'): batch.absorb(part)
        batch.make(rig,collection('11 | Export batches'))
    sc.frame_set(0)
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(
        filepath=str(GLB),export_format='GLB',export_yup=True,
        export_materials='EXPORT',export_vertex_color='ACTIVE',export_all_vertex_colors=False,
        export_texcoords=False,export_normals=True,export_tangents=False,export_attributes=False,
        export_cameras=False,export_lights=False,export_extras=True,
        export_animations=True,export_animation_mode='ACTIONS',export_merge_animation='ACTION',
        export_anim_single_armature=True,export_force_sampling=True,export_frame_range=False,
        export_frame_step=1,export_anim_slide_to_zero=True,export_optimize_animation_size=True,
        export_optimize_animation_keep_anim_armature=True,export_reset_pose_bones=True,
        export_skins=True,export_rest_position_armature=True,export_morph=False,
        export_leaf_bone=False,export_apply=False,export_def_bones=False,
        export_armature_object_remove=False,export_hierarchy_flatten_bones=False,
        export_use_gltfpack=False,export_draco_mesh_compression_enable=False)
    write_notes(manifest())

if __name__=='__main__':
    main()
