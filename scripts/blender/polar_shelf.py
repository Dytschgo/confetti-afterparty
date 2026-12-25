"""Build the Last Latitude ice shelf and its paired transit lamps. Blender 5.3.
Run Blender --background --factory-startup --python-exit-code 1 --python polar_shelf.py
Uses the game's existing Y-up contract hall primitives and writes to assets/props.
"""
import sys
from pathlib import Path
from collections import defaultdict
from math import pi, tau, sin, cos, sqrt
from random import Random
import bpy
from mathutils import Vector as V
BASE=Path(__file__).resolve().parents[2]
OUT=BASE/"assets/props"
sys.dont_write_bytecode=True
sys.path.insert(0,str(BASE/'scripts/blender'))
import contract_halls as h
from contract_halls import X,Y,Z,O,slab,add,quad,spar,gem,basis,arc,material,point

def init(slug):
    global r
    r=Random(428)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    h.slug=slug
    h.batches=defaultdict(lambda:([],[]))
    basis()
    h.mats={k:material(k,c,m,rough,em) for k,c,m,rough,em in (
        ('Blue vein','3de2df',.1,.34,.62),('Frost','d5f6fe',.015,.72,.28),('Windward','86d8ef',.02,.45,.27),
        ('Lee','4772ab',.07,.41,.34),('Glacial core','1b7896',.12,.31,.31),
        ('Snow shadow','9ebfdf',.01,.68,.22),('Distant ridges','444575',.02,.8,.45),
        ('Blue floe','70abc9',.18,.41,.14),('Blue floe light','76b1ce',.18,.41,.14),
        ('Blue floe shade','68a4c4',.18,.41,.14),('Midnight sea','102e50',.28,.31,.48),
        ('Refraction','2d7397',.15,.36,.49),('Polar iron','192e44',.33,.39,.14),
        ('Hotel green','126460',.19,.42,.23),('Gilt','efb557',.52,.31,.24),
        ('Rescue vermilion','ea5e3e',.15,.53,.28),('Beacon','fff0ac',.02,.37,1.7),
        ('Ion','5cfff2',.04,.28,1.18),('Sky','ffffff',.0,1,0))}
def tri(m,a,b,c):
    add(m,[a,b,c],[(0,1,2)])

def wedge(m,p,q,w):
    v=(q-p).normalized().cross(Y)*w
    tri(m,p-v,p+v,q)

def floe():
    # Continuous irregular triangulation. Every surface vertex stays on one plane.
    nodes={}
    for i in range(17):
        for j in range(19):
            x=-24+3*i+(r.uniform(-.83,.83) if i not in (0,16) else 0)
            z=-28+56*j/18+(r.uniform(-.85,.85) if j not in (0,18) else 0)
            nodes[i,j]=V((x,0,z))
    for i in range(16):
        for j in range(18):
            a,b,c,d=[nodes[x,y] for x,y in ((i,j),(i,j+1),(i+1,j+1),(i+1,j))]
            for face in ((a,b,c),(a,c,d)):
                tri(r.choice(['Blue floe']*5+['Blue floe light','Blue floe shade']),*face)
    slab('Glacial core',(0,-1.35,0),(48,2.69,56))
    # Fine branching fracture filaments sit just above the tile, kept low-contrast.
    for k in range(32):
        a=tau*k/32
        d=V((cos(a),0,sin(a)))
        p=d*min(23.94/max(abs(d.x),.01),27.94/max(abs(d.z),.01))+Y*.002
        for j in range(r.randint(3,8)):
            q=p-1.2*d+d.cross(Y)*r.uniform(-.43,.43)
            if abs(q.x)>23.97 or abs(q.z)>27.97: break
            wedge('Windward',p,q,r.uniform(.018,.052))
            if j>0 and r.random()<.5:
                wedge('Snow shadow',p,p-d*.65+d.cross(Y)*r.uniform(-.45,.45),.019)
            p=q
    # Polar star floor engraving, two interrupted rings and a long north needle.
    for j in range(120):
        a,b=tau*j/120,tau*(j+.97)/120
        d=X*cos(a)-Z*sin(a)
        e=X*cos(b)-Z*sin(b)
        for rad,w,m in ((3.95,.042,'Gilt'),(4.13,.023,'Windward')):
            p=Y*.003
            quad(m,p+rad*d,p+(rad+w)*d,p+(rad+w)*e,p+rad*e)
        if j%3==0:
            wedge('Windward',Y*.003+3.84*d,Y*.003+d*(3.41 if j%15==0 else 3.66),.055)
    for j in range(16):
        a=tau*j/16
        d=X*cos(a)-Z*sin(a)
        side=d.cross(Y)
        tip=Y*.003+d*(3.78 if j==4 else 3.25 if j%4==0 else 2.13 if j%2==0 else 1.16)
        p=Y*.003+d*.60
        tri('Gilt' if j%4==0 else 'Glacial core',p,p+side*.11,tip)
        tri('Frost',p-side*.11,p,tip)
    # Broken snow lip and a few sheltered outcroppings outside the play rectangle.
    for yaw,s,span in ((0,28,24),(pi,28,24),(pi/2,24,28),(-pi/2,24,28)):
        basis(yaw)
        n=36
        for i in range(n):
            x=-span+(i+.5)*2*span/n
            z=-s-r.uniform(.85,1.48)
            berg(V((x,-2.25,z)),r.uniform(1.42,2.0),1.37,r.uniform(.10,.42),6,True)
        for x in (-span*.8,-span*.44,span*.44,span*.8):
            lantern(V((x,.015,-s-.36)),1.08)
    basis()

def berg(base,rx,rz,top,n=8,lip=False,far=False):
    # Irregular upper shelf, blue fracture belt, and a compressed snow cap.
    toe=Y*base.y
    pos=base-toe
    vs=[]
    contour=[(rx*X*cos(tau*i/n)-rz*Z*sin(tau*i/n))*r.uniform(.82,1.1) for i in range(n)]
    bias=X*r.uniform(-.24,.24)*rx+Z*r.uniform(-.2,.2)*rz
    height=top-base.y
    rows=[(0.,1.),(.77,.78),(.95,.66),(1.,.45)]
    if far or lip: rows=[(0.,1.),(.94,.78),(1.,.46)]
    for j,(y,rad) in enumerate(rows):
        row=[]
        for i,d in enumerate(contour):
            yy=base.y+height*(y+(r.uniform(-.072,.032) if j else 0))
            p=pos+Y*yy+rad*d+y*bias
            if lip:
                p.z=min(p.z,base.z+.83)
                if yy>0: p.z=min(p.z,base.z+.78)
            row.append(p)
        if j:
            for i in range(n):
                f=(i+1)%n
                m=('Distant ridges' if far else ('Glacial core' if j==1 else 'Windward'))
                if j==len(rows)-1: m='Snow shadow' if far else 'Frost'
                tri(m,vs[i],vs[f],row[f])
                tri(m if lip or far else r.choice([m,m,'Lee','Windward']),vs[i],row[f],row[i])
        vs=row
    for i in range(n):
        tri('Snow shadow' if far else 'Frost',vs[i],vs[(i+1)%n],pos+Y*top+bias)

def arch():
    # A curved sea cave with a crown of pale ice and a scalloped blue soffit.
    front=[]
    for i in range(25):
        a=pi*i/24
        normal=V((cos(a),sin(a),0))
        c=V((18*cos(a)-1.8*sin(a),22*sin(a)-3.5,-53+1.6*sin(3*a)))
        row=[c+normal*(offset+r.uniform(-.82,.82))+Z*(depth+r.uniform(-.9,.9)) for offset,depth in
             ((-3,-4),(-4.1,-1),(-3.6,3),(-.7,5.3),(2.5,4.2),(3.15,3.5),(3.3,-2.6),(2.2,-4.1))]
        if i:
            for j,m in enumerate(('Lee','Glacial core','Glacial core','Windward','Snow shadow','Frost','Windward','Lee')):
                k=(j+1)%8
                tri(m,front[j],row[k],row[j])
                tri(r.choice([m,m,'Windward' if j>1 else 'Lee']),front[j],front[k],row[k])
        if 5<=i<=18:
            for j in range(3):
                p=row[2]+Z*r.uniform(-.65,.65)+normal*.62+X*r.uniform(-.7,.7)
                spar('Windward' if j else 'Frost',p,p-Y*r.uniform(.96,3.3),r.uniform(.11,.45),5,.028)
        front=row
    for s in (-1,1):
        for k in range(6):
            p=V((s*(20+k*2.9),-2.6,-48+r.uniform(-4,3)))
            berg(p,r.uniform(4.2,7.8),r.uniform(3,6),r.uniform(5,14),8)

def sea():
    c=Y*-2.02
    for i in range(96):
        a,b=tau*i/96,tau*(i+1)/96
        tri('Midnight sea',c,c+134*(X*cos(a)-Z*sin(a)),c+134*(X*cos(b)-Z*sin(b)))
    for k in range(940):
        a=r.uniform(0,tau)
        d=X*cos(a)-Z*sin(a)
        dist=r.uniform(29,90)
        p=c+d*dist+Y*.016
        if abs(p.x)<24 and abs(p.z)<28: continue
        v=d.cross(Y)*r.uniform(.45,3.8)
        w=d*r.uniform(.05,.25)
        quad('Refraction' if k%7 else 'Windward',p+w,p-v,p-w,p+v)
    for i in range(88):
        a=tau*i/88
        p=V((cos(a),0,-sin(a)))*r.uniform(88,110)-Y*3
        berg(p,r.uniform(10,21),r.uniform(10,17),r.uniform(7,26),7,far=True)
    for i in range(44):
        a=tau*i/44
        p=V((cos(a),0,-sin(a)))*r.uniform(48,78)-Y*2.5
        if p.z<0 and abs(p.x)<32: continue
        berg(p,r.uniform(5,10),r.uniform(4,8),r.uniform(2,18),8)
    for i in range(84):
        a=r.uniform(0,tau)
        p=(cos(a)*X-sin(a)*Z)*r.uniform(31,62)-Y*2.3
        if abs(p.x)<28 and abs(p.z)<32: continue
        berg(p,r.uniform(.72,3.0),r.uniform(.65,2.4),r.uniform(-1.85,-.78),5)
    arch()

def lantern(p,height,hero=False):
    # Brass weatherproof deck light with a protective outer cage.
    n=12 if hero else 6
    if not hero: spar('Polar iron',p-Y*2.17,p,.235,6)
    for a,b,rad,m in ((0,.10,.34,'Polar iron'),(.10,.14,.33,'Gilt'),(.14,.20,.26,'Hotel green'),
                       (.20,.61,.16,'Hotel green'),(.61,.65,.22,'Gilt'),(.65,.87,.19,'Beacon'),
                       (.87,.91,.25,'Polar iron'),(.91,.96,.23,'Gilt')):
        spar(m,p+Y*(height*a),p+Y*(height*b),rad,n,.10 if a==.91 else None)
    for i in range(4):
        d=(X*cos(tau*i/4)+Z*sin(tau*i/4))*.207
        spar('Polar iron',p+d+Y*(height*.647),p+d+Y*(height*.89),.023,4)
    gem('Ion',p+Y*(height*.96),.10,1.1)
    if hero:
        for hgt in (.22,.31,.51,.58):
            spar('Gilt',p+Y*(height*hgt),p+Y*(height*hgt+.04),.177,12)
        for s in (1,-1):
            q=p+Z*.164*s+Y*(height*.416)
            slab('Polar iron',q,(.344,.48,.054),.036)
            gem('Ion',q+Z*.034*s,.108,1.6)
        for i in range(8):
            d=(X*cos(tau*i/8)+Z*sin(tau*i/8))*.283
            spar('Gilt',p+d+Y*.403,p+d+Y*.446,.029,6)

def science():
    # West listening station. A small landing stage with a parabolic dish.
    basis(pi/2,(-28,0,-9))
    for x in (-5,-1.6,1.6,5):
        for z in (-2.8,2.8):
            spar('Polar iron',(x,-2.25,z),(x,.1,z),.24)
            spar('Gilt',(x,-.7,z),(x,-.24,z),.25)
    slab('Polar iron',(0,.10,0),(11.6,.52,6.8))
    slab('Frost',(0,.39,0),(11.62,.085,6.82))
    for x in [-4.8,-2.4,0,2.4,4.8]:
        slab('Gilt',(x,.16,3.405),(1.6,.094,.052))
    slab('Hotel green',(-1.9,2.37,-.58),(6.4,3.9,4.75),.32)
    for y in (.71,3.94,4.28):
        slab('Gilt',(-1.9,y,-.58),(6.49,.115,4.80))
    slab('Frost',(-1.9,4.43,-.58),(6.92,.28,5.14),.12)
    for x in (-4.34,-3.18,-2.02,-.86):
        slab('Polar iron',(x,2.64,1.87),(1.06,1.34,.19),.074)
        slab('Beacon',(x,2.64,1.977),(.91,1.17,.055),.036)
        slab('Gilt',(x,2.91,2.01),(.92,.057,.039))
        slab('Polar iron',(x,2.64,2.01),(.044,1.16,.043))
        slab('Frost',(x,3.34,1.984),(1.11,.074,.24))
    slab('Polar iron',(.50,1.91,1.85),(1.31,2.98,.18),.08)
    slab('Rescue vermilion',(.50,1.87,1.96),(1.115,2.83,.08),.034)
    for mat,rad,z in [('Gilt',.346,2.01),('Polar iron',.28,2.032),('Ion',.218,2.06)]:
        spar(mat,(.50,2.44,z),(.50,2.44,z+.034),rad,12)
    slab('Gilt',(.89,1.54,2.085),(.048,.34,.14))
    for side in (-1,1):
        for z in (-2.2,-.81,.58):
            slab('Polar iron',(-1.9+3.21*side,2.57,z),(.1,1.43,1.2))
            slab('Beacon',(-1.9+3.28*side,2.57,z),(.09,1.23,1.0))
    for i in range(3):
        base=V((-3.65+i*.41,4.56,-1.44))
        spar('Polar iron',base,base+Y*(1.55-.29*i),.148)
        spar('Gilt',base+Y*(1.21-.29*i),base+Y*(1.36-.29*i),.181)
    mast(V((-1.3,4.57,-1.5)),3.8)
    for x in (-5.29,-2.6,-.7,2.55,5.29):
        spar('Polar iron',(x,.42,3.21),(x,1.47,3.21),.05)
    for y in (.96,1.46):
        for a,b in ((-5.3,-.69),(2.55,5.3)):
            spar('Gilt',(a,y,3.21),(b,y,3.21),.04)
    for side in (-1,1):
        p=V((3.45,.44,0))+X*side
        spar('Gilt',p,p-side*X*.78+Y*2.72,.12)
        spar('Polar iron',p,p-side*X*.78+Y*2.72+Z*.8,.11)
    p=V((3.45,3.16,0))
    axis=V((.15,.76,.66)).normalized()
    u=axis.cross(X).normalized()
    v=axis.cross(u)
    spar('Polar iron',p-axis*.43,p+axis*.28,.39,12)
    for i in range(18):
        a,b=tau*i/18,tau*(i+1)/18
        q,r0=cos(a)*u+sin(a)*v,cos(b)*u+sin(b)*v
        tri('Snow shadow',p,p+q*1.2+axis*.26,p+r0*1.2+axis*.26)
        quad('Frost' if i%2 else 'Windward',p+q*1.2+axis*.26,p+q*2.31+axis*.98,
             p+r0*2.31+axis*.98,p+r0*1.2+axis*.26)
        spar('Gilt',p+q*2.31+axis*.98,p+r0*2.31+axis*.98,.045,5)
        spar('Hotel green',p-axis*.14,p+q*2.31+axis*.94,.037,4)
        if i%6==0: spar('Polar iron',p+q*2.31+axis*.98,p+axis*2.12,.034,5)
    spar('Gilt',p+axis*1.96,p+axis*2.38,.18,10)
    gem('Ion',p+axis*2.43,.16)
    basis()

def mast(p,length):
    spar('Polar iron',p,p+Y*length,.082,8,.054)
    for j in range(4):
        q=p+Y*(length*(j+.3)/4)
        spar('Rescue vermilion',q,q+Y*(length*.09),.086)
    for y in (.75,.91):
        q=p+Y*(length*y)
        spar('Gilt',q-X*.8,q+X*.8,.044)
        for s in (-1,1):
            spar('Polar iron',q+s*.75*X-.12*Y,q+s*.75*X+.24*Y,.04)
    gem('Beacon',p+Y*length,.13,1.55)
    q=p+Y*(length*.55)
    for i in range(3):
        b=q+V((.43,-.03,.12*(-1)**i))
        for a,d in ((q,b),(b,q)):
            quad('Rescue vermilion' if i!=1 else 'Frost',a,d,d-.52*Y,a-.52*Y)
        q=b

def camp():
    # East drill platform with twin instrument cases, cable reel and a striped mast.
    basis(-pi/2,(27,0,13))
    slab('Glacial core',(0,-1.05,0),(9,2.45,5.5))
    slab('Frost',(0,.19,0),(9.01,.21,5.51))
    p=V((-1.8,.30,.42))
    spar('Polar iron',p,p+.42*Y,.63)
    mast(p,6.4)
    for d in (-1,1):
        spar('Gilt',p+3.6*Y,p+2.06*d*X,.024,5)
        spar('Polar iron',p+2.06*d*X,p+2.06*d*X+Y*.28,.1)
    for x,y in ((1.35,.87),(3.08,.87),(2.19,2.00)):
        slab('Rescue vermilion',(x,y,1.05),(1.68,1.095,1.58),.084)
        for side in (-1,1):
            slab('Polar iron',(x+.58*side,y,1.05),(.12,1.13,1.613))
            slab('Gilt',(x+.58*side,y,1.88),(.16,.18,.058))
        slab('Frost',(x,y+.57,1.05),(1.63,.055,1.55))
        slab('Polar iron',(x,y,1.86),(.59,.28,.05))
        slab('Gilt',(x,y,1.90),(.47,.065,.02))
    for y in [0,.66]:
        p=V((-.35,.62+y,1.62))
        spar('Polar iron',p-Z*.35,p+Z*.35,.32,12)
        for s in (-1,1):
            spar('Gilt',p+Z*s*.35,p+Z*s*.39,.35,12)
            spar('Polar iron',p+Z*s*.39,p+Z*s*.42,.12,8)
    basis()

def sky():
    # Inward hemisphere with interpolated cobalt-to-violet twilight.
    nodes=[]
    polys=[]
    hues=[]
    n=56
    for j,(a,color) in enumerate(((-.09,(.20,.09,.31)),(.018,(.31,.134,.27)),
               (.146,(.14,.076,.25)),(.36,(.041,.029,.138)),
               (.64,(.012,.016,.072)),(.96,(.004,.007,.036)),(1.31,(.002,.004,.021)))):
        for i in range(n):
            t=tau*i/n
            nodes.append(point((135*cos(a)*cos(t),135*sin(a),135*cos(a)*sin(t))))
            hues.append((*color,1))
            if j:
                f=(j-1)*n+i
                k=(j-1)*n+(i+1)%n
                polys.append((f,k,k+n,f+n))
    for i in range(n): polys.append((6*n+i,6*n+(i+1)%n,7*n))
    nodes.append(point((0,135,0)))
    hues.append((.001,.002,.018,1))
    g=bpy.data.meshes.new('PolarSky')
    g.from_pydata(nodes,[],polys)
    g.update()
    colors=g.color_attributes.new(name='COLOR_0',type='FLOAT_COLOR',domain='POINT')
    for i,c in enumerate(hues): colors.data[i].color=c
    g.materials.append(h.mats['Sky'])
    obj=bpy.data.objects.new('PolarSky',g)
    bpy.context.collection.objects.link(obj)
    # Thin star kites with brighter cross-shaped glints on the navigational stars.
    for i in range(560):
        t=r.random()*tau
        a=r.uniform(.11,1.45)
        d=V((cos(a)*cos(t),sin(a),cos(a)*sin(t)))
        p=d*120
        u=d.cross(Y).normalized()
        v=u.cross(d)
        size=r.uniform(.043,.21)
        if i%23:
            quad('Frost' if i%3 else 'Ion',p+size*u,p+size*v,p-size*u,p-size*v)
        else:
            for j in range(4):
                tri('Beacon',p+v*.68,p+u*.11,p-u*.11)
                v,u=u,-v
    return obj

def weather():
    basis(0,(8,0,-18))
    for m,y,hh,radius in [('Polar iron',0,.11,.495),('Gilt',.11,.16,.457),('Hotel green',.16,.4,.336),
                           ('Polar iron',.4,3.69,.079),('Gilt',.46,.55,.18),('Gilt',.74,.82,.17),
                           ('Rescue vermilion',1.96,2.41,.09),('Frost',2.41,2.72,.09),
                           ('Rescue vermilion',2.72,3.13,.09),('Gilt',3.13,3.25,.12),
                           ('Gilt',3.48,3.62,.135),('Beacon',3.62,3.88,.097)]:
        spar(m,(0,y,0),(0,hh,0),radius,12)
    gem('Gilt',(0,3.89,0),.105,.71,8)
    for i in range(3):
        d=X*cos(tau*i/3)+Z*sin(tau*i/3)
        spar('Gilt',Y*.79,Y*.16+d*.399,.033)
    slab('Hotel green',(0,1.45,0),(.693,1.03,.39),.072)
    slab('Gilt',(0,1.45,.201),(.633,.94,.046),.02)
    slab('Polar iron',(0,1.45,.228),(.607,.91,.036),.015)
    for z,m,rad in ((.254,'Gilt',.235),(.277,'Frost',.207)):
        spar(m,(0,1.61,z-.016),(0,1.61,z+.016),rad,20)
    for i in range(13):
        t=pi*i/12
        d=X*cos(t)+Y*sin(t)
        spar('Polar iron',d*.152+Y*1.61+Z*.3,d*.194+Y*1.61+Z*.3,.009,4)
    spar('Rescue vermilion',(0,1.61,.302),(.098,1.741,.302),.014)
    gem('Polar iron',(0,1.61,.306),.032)
    for i in range(-2,3):
        slab('Ion' if i<2 else 'Beacon',(.091*i,1.287,.251),(.071,.062,.015))
    for i in range(3):
        slab('Gilt',(0,1.082+i*.045,.255),(.357,.016,.016))
    slab('Frost',(0,1.981,0),(.758,.069,.48),.03)
    basis()

def rotor():
    # A separately pivoted cup anemometer. Leave the mast and its lamp fixed.
    bpy.ops.object.select_all(action='DESELECT')
    h.batches=defaultdict(lambda:([],[]))
    spar('Hotel green',-Y*.066,Y*.066,.119,12)
    spar('Gilt',-Y*.052,-Y*.035,.125,12)
    for i in range(3):
        a=tau*i/3
        d=X*cos(a)+Z*sin(a)
        f=d.cross(Y)
        spar('Polar iron',d*.105,d*.354,.022,8)
        c=d*.361
        for j in range(12):
            u=d*cos(j*tau/12)-Y*sin(j*tau/12)
            v=d*cos((j+1)*tau/12)-Y*sin((j+1)*tau/12)
            tri('Rescue vermilion',c-f*.112,c+u*.082-f*.066,c+v*.082-f*.066)
            quad('Rescue vermilion',c+u*.082-f*.066,c+u*.112+f*.044,c+v*.112+f*.044,c+v*.082-f*.066)
            quad('Gilt',c+u*.112+f*.044,c+u*.093+f*.044,c+v*.093+f*.044,c+v*.112+f*.044)
            tri('Polar iron',c+u*.093+f*.044,c-f*.077,c+v*.093+f*.044)
    h.finish()
    obj=bpy.context.active_object
    obj.name=obj.data.name="WindRotor"
    obj.location=point((8,3.4,-18))
    return len(obj.data.loop_triangles)

def snowline():
    # Cornices outside the walking footprint turn to windblown streaks inboard.
    rng=Random(907)
    for yaw,span,depth in ((0,24,28),(pi,24,28),(pi/2,28,24),(-pi/2,28,24)):
        basis(yaw)
        for k in range(20):
            x=-span+span*(k+.5)/10
            extent=rng.uniform(.96,1.98)
            high=rng.uniform(.24,.81)
            old=None
            for i in range(9):
                t=i/4-1
                lift=(1-t*t)*high*rng.uniform(.79,1.04)
                cx=x+extent*t
                row=[V((cx,-.055,-depth-.015)),V((cx+.09,lift*.46,-depth-.24)),
                     V((cx+.19,lift,-depth-.59)),V((cx+.75,-.032,-depth-1.58))]
                if old:
                    for j in range(3):
                        m=('Snow shadow','Frost','Windward')[j]
                        quad(m,old[j],row[j],row[j+1],old[j+1])
                old=row
            for j in range(6):
                p=V((x+rng.uniform(-.86,.86),.004,-depth+rng.uniform(.045,.41)))
                wedge('Frost' if j%3 else 'Windward',p,p+V((.7,0,rng.uniform(.43,2.5))),rng.uniform(.017,.083))
        # Interlocked ice faults with a fine core and short split ends.
        for k in range(6):
            x=(k-2.5)*span/3
            reach=rng.uniform(5.9,11.2)
            if yaw==0 and k==4: reach=4.2
            slope=rng.uniform(-.22,.22)
            for j in range(10):
                x1=x+rng.uniform(-.61,.61)+slope
                width=.093*(1-j*.083)
                a=V((x,.006,-depth+j*reach/10))
                b=V((x1,.006,-depth+(j+1)*reach/10))
                quad('Glacial core',a-X*width,b-X*width*.917,b+X*width*.917,a+X*width)
                quad('Blue vein',a-X*width*.23+Y*.002,b-X*width*.20+Y*.002,b+X*width*.23+Y*.002,a+X*width*.25+Y*.002)
                if j%3==1:
                    side=(-1)**j
                    start=b+X*side*width*.95
                    mid=start+X*side*.63+Z*.57
                    wedge('Windward',start,mid,width*.75)
                    wedge('Blue vein',mid,mid+X*side*.89+Z*.19,width*.43)
                x=x1
    basis()

def ice_path():
    # Recessed-looking survey route runs from the arrival threshold to the gauge.
    for j in range(16):
        t=j/15
        p=V((8*sin(pi*t*.5),.009,21.4-35.65*t))
        d=V((4*pi*cos(pi*t*.5),0,-35.65)).normalized()
        s=d.cross(Y)
        for side in [-1,1]:
            v=s*side
            a=p+d*.19
            b=p-d*.109+v*.42
            for m,u,w in [('Glacial core',0.,.158),('Ion' if j%4!=3 else 'Beacon',.003,.073)]:
                f=a+Y*u
                g=b+Y*u
                # Separate halves indexed by side, meeting on the central axis.
                if side==-1: quad(m,f,g,g-d*w,f-d*w)
                else: quad(m,f,f-d*w,g-d*w,g)
            for i in range(2):
                c=p-v*.89+d*(i*.39-.32)
                wedge('Windward',c,c+d*.32,.048)
    # Instrument calibration scale. Leave the beacon feet and gauge base clear.
    c=V((8,.009,-18))
    for i in range(120):
        a=tau*i/120
        u=X*cos(a)-Z*sin(a)
        v=X*cos(a+.047)-Z*sin(a+.047)
        for rad,w,m in [(2.74,.18,'Glacial core'),(2.991,.042,'Gilt'),(.64,.066,'Ion')]:
            quad(m,c+u*rad,c+u*(rad+w),c+v*(rad+w),c+v*rad)
        if i%2==0:
            wedge('Ion' if i%10 else 'Beacon',c+u*2.67,c+u*(2.48 if i%10 else 2.24),.041 if i%10 else .095)
        if i%15==0:
            p=c+u*.81
            d=u.cross(Y)*.149
            tip=c+u*(1.16 if i%60==0 else 2.1 if i%30==0 else 1.68)
            tri('Gilt',p,p+d,tip)
            tri('Ion' if i==30 else 'Windward',p-d,p,tip)

def export():
    h.finish()
    obj=bpy.context.active_object
    n=len(obj.data.loop_triangles)
    if h.slug=='shelf':
        sky_obj.data.calc_loop_triangles()
        n+=len(sky_obj.data.loop_triangles)+rotor()
        print("TOTAL",n)
    assert n<45000,n
    bpy.ops.export_scene.gltf(filepath=str(OUT/('polar-'+h.slug+'.glb')),export_format='GLB',
          export_vertex_color='ACTIVE',export_texcoords=False,export_animations=False,export_cameras=False,export_lights=False)

init('shelf')
floe()
sea()
science()
camp()
weather()
snowline()
ice_path()
sky_obj=sky()
export()
init('beacon')
for x in [-1.6,1.6]: lantern(V((x,0,0)),2.9,True)
export()
