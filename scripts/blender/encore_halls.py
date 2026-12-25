"""Build the three Grand Tour encore venues using Blender 5.3.
blender --background --factory-startup --python-exit-code 1 --python scripts/blender/encore_halls.py
With -- --previews, render entrance views into evidence/encore-halls.
"""
from collections import defaultdict
from math import sin, cos, tau, pi, sqrt
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector as V

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import contract_halls as h
from contract_halls import X, Y, Z, slab, spar, arc, gem, basis, quad, add
from prop_mesh import material, point


# Reuse the calibrated floor, machined profiles and export batching. Each
# animated assembly is modelled about its own local pivot, with no rig nodes.
FINISHES = [
    ("foundry", "634537", "232230", "75504c", "de9260", "ffe9b2", "ff9d31", "ff5627", "ee6f44", "611e32", "542638"),
    ("tidal", "205368", "121f49", "226582", "dfad67", "d9ffff", "64ffff", "ff87ae", "10609a", "082754", "114779"),
    ("express", "70696e", "141c33", "194649", "d8a260", "ffedc3", "ffd180", "ff4f42", "8d7aa7", "13284d", "373567"),
]
OUT = h.OUT
PREVIEW = h.ROOT / "evidence/encore-halls"
WALLS = [(0, (0,0,-11), 26, 7), (pi,(0,0,11),26,7),
         (pi/2,(-13,0,0),22,6), (-pi/2,(13,0,0),22,6)]


def batch(name, pivot=(0,0,0)):
    h.finish()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    obj.location = point(pivot)
    bpy.ops.object.select_all(action="DESELECT")
    h.batches = defaultdict(lambda: ([],[]))
    basis()


def sky(bottom):
    for i in range(56):
        a, b = tau*i/56, tau*(i+1)/56
        u, v = V((cos(a)*62,0,sin(a)*62)), V((cos(b)*62,0,sin(b)*62))
        quad("sky",u-12*Y,v-12*Y,v+70*Y,u+70*Y)
        add("sky",[u+70*Y,v+70*Y,Y*70],[(0,1,2)])
        add(bottom,[u-Y*2,-Y*2,v-Y*2],[(0,1,2)])


def bridge():
    # Riveted gallery wrapped around a furnace assembly.
    h.facade()
    for yaw, origin, span, n in WALLS:
        basis(yaw,origin)
        for hgt, r, m in ((6.21,.16,"panel"),(6.59,.12,"metal"),(6.85,.045,"glow")):
            spar(m,(-span/2,hgt,.39),(span/2,hgt,.39),r,12)
            for k in range(n):
                x = (k+.5)*span/n - span*.5
                spar("iron",(x-.047,hgt,.39),(x+.047,hgt,.39),r+.043,10)
        for k in range(n):
            x = (k+.5)*span/n - span*.5
            slab("iron",(x,6.49,.56),(.083,.98,.08))
            slab("iron",(x,6.96,.31),(.083,.055,.57))
            for sign in (-1,1):
                spar("panel",(x+sign*1.65,1.0,0),(x+sign*1.1,1.52,0),.065)
    basis()
    for z in (-10.8,-5.4,0,5.4,10.8):
        for y in (7.5,8.8):
            slab("iron",(0,y,z),(26,.22,.4))
            slab("panel",(0,y-.1,z),(26,.065,.56))
        for i in range(20):
            spar("panel",(-13+i*1.3,7.5+1.3*(i%2),z),(-11.7+i*1.3,8.8-1.3*(i%2),z),.085)
        for x in (-9,9):
            spar("metal",(x,7.4,z),(x,5.92,z),.041)
            spar("iron",(x,6.2,z),(x,5.85,z),.19,12,.49)
            spar("glow",(x,5.85,z),(x,5.78,z),.43,16)
    for side in (-1,1):
        slab("iron",(side*9.1,9.07,0),(8.22,.14,22.4))
        for x in range(6,13):
            slab("metal",(side*x,8.96,0),(.064,.09,22.4))
        for i in range(24):
            # A sawtooth hazard stripe just inside the inlay.
            x,z = side*11.18,-9.4+.8*i
            quad("glow",(x-.13,.0021,z),(x-.13,.0021,z+.3),(x+.13,.0021,z+.56),(x+.13,.0021,z+.26))


def foundry():
    sky("accent")
    bridge()
    for yaw, *_ in WALLS:
        basis(yaw)
        for j in range(12):
            x = (j-5.5)*4.9
            z = -h.rand.uniform(27,36)
            top = h.rand.uniform(7,18)
            slab("far",(x,1,z),(4.5,5,4.8))
            spar("far",(x,0,z),(x,top,z),1.65,12,.86)
            for k in range(3):
                spar("glow" if k==2 else "iron",(x,top-.8*k,z),(x,top-.18-.8*k,z),1.04+k*.06,12)
            for k in range(20):
                gem("glow",(x+h.rand.uniform(-2,2),h.rand.uniform(0,13),z+6),h.rand.uniform(.014,.064),1.9,4)
        for x in (-9,9):
            # Copper blast vessels with a spillway of molten metal.
            for y, a, b, r, m in [(0,1.45,2.2,3,"panel"),(3,2.2,2.2,4.8,"iron"),
                                  (7.8,2.2,1.4,1.3,"panel"),(9.1,1.4,1,3.1,"iron")]:
                spar(m,(x,y,-19),(x,y+r,-19),a,20,b)
            for y in (3.1,4,6.9,7.72):
                spar("metal",(x,y,-19),(x,y+.12,-19),2.28,20)
            for j in range(16):
                slab("glow",(x+(j-7.5)*.17,5.42,-16.76),(.085,2.2,.031))
            spar("metal",(x,2,-19),(x,2,-15.8),.54,12)
            spar("accent",(x,1.9,-15.8),(x,-2,-15.8),.4,12)
    basis()
    for x in (-3.8,3.8):
        spar("iron",(0,4,-15),(x,-1.9,-15),.42)
    spar("iron",(0,4,-18),(0,4,-13),.7,24)
    batch("FurnaceGallery")
    # Only the pivot. polish_foundry.py swaps in the finished wheel afterwards.
    arc("white",(0,0,0),3.9,.1,count=72)
    batch("Flywheel",(0,4,-14))


def tidal():
    sky("far")
    # Submerged tunnel with deep riveted portholes and reinforced acrylic roof.
    for yaw,origin,span,n in WALLS:
        basis(yaw,origin)
        slab("iron",(0,.52,-.07),(span,1.04,.38))
        slab("panel",(0,.57,.131),(span,.64,.12))
        slab("metal",(0,.98,.19),(span,.072,.18))
        slab("glow",(0,.25,.19),(span,.039,.062))
        step = span / n
        for j in range(n):
            x = (j+.5)*step-span/2
            for r, m, thick in ((1.70,"iron",.135),(1.55,"metal",.055),(1.47,"glow",.021)):
                arc(m,(x,2.94,0),r,thick,count=36)
            for k in range(12):
                a = k*tau/12
                p = V((x+1.71*cos(a),2.94+1.71*sin(a),.088))
                spar("metal",p,p+.092*Z,.073)
            spar("metal",(x,1,0),(x,1.36,0),.116)
            spar("panel",(x-step/2,.8,0),(x-step/2,7.9,0),.11)
            arc("panel",(x,4.96,0),step/2,.075,0,pi,count=16)
            spar("iron",(x,4.55,0),(x,6.8,0),.037)
        # Retain the original RNG state for the animated silver shoal
        # (22 outcrops x 4 draws and 34 coral groups x 13 draws per wall).
        for _ in range(22*4+34*13):
            h.rand.random()
    basis()
    for z in (-11,-7.33,-3.67,0,3.67,7.33,11):
        for j in range(20):
            a,b=pi*j/20,pi*(j+1)/20
            p,q = [V((13*cos(t),7.78+3.5*sin(t),z)) for t in (a,b)]
            spar("iron",p,q,.125)
            spar("glow",p-Y*.135,q-Y*.135,.023,6)
    # Jellyfish lanterns each trail three spiralling light filaments.
    for x,z in ((-6,-6),(6,-6),(0,-8),(-8,2),(8,2)):
        seat=7.78+3.5*sqrt(1-(x/13)**2)
        spar("iron",(x,seat,-11),(x,seat,11),.083)
        spar("metal",(x,seat-.14,z),(x,seat+.08,z),.17,10)
        y=6.84 if x else 6.0
        spar("metal",(x,y,z),(x,seat,z),.026)
        for k in range(6):
            r=lambda i: .98*sqrt(1-(i/6.05)**2)
            spar("white" if k else "accent",(x,y+k*.105,z),(x,y+(k+1)*.105,z),r(k),24,r(k+1))
        arc("metal",(x,y,z),1,.047,horizontal=True)
        for j in range(6):
            def tip(i):
                phi=j*tau/6+i*.4
                return V((x+.65*cos(phi),y-i*.122,z+.65*sin(phi)))
            for i in range(9):
                spar("glow" if j%2 else "accent",tip(i),tip(i+1),.026,5)
            gem("white",tip(9),.068,1.75)
    batch("GlassReef")
    import tidal_reef
    tidal_reef.build(WALLS)
    for i in range(65):
        x=h.rand.uniform(-10,10)
        y=5.32+1.0*sin(x*.43)+h.rand.uniform(-1.14,1.14)
        z=h.rand.uniform(-1.1,1.1)
        r=h.rand.uniform(.19,.44)
        p=V((x,y,z))
        spar("water",p-X*r,p,r*.10,6,r*.46)
        spar("white" if i%4 else "accent",p,p+X*r,r*.46,6,.016)
        spar("glow",p-X*r,p-X*r*1.43,.032,4,r*.51)
        gem("iron",p+X*r*.43+Z*r*.28,r*.083,1.0,6)
    batch("Shoal",(0,0,-21))

def express():
    import express_viaduct
    sky("far")
    # A concourse with a glazed barrel vault and iron fanlight ribs.
    h.idx=1
    h.facade()
    h.roof()
    for yaw,origin,span,n in WALLS:
        basis(yaw,origin)
        for i in range(n):
            x = (i+.5)*span/n-span/2
            slab("panel",(x,4.79,.18),(1.91,.49,.17),.055)
            slab("metal",(x,4.79,.28),(1.82,.41,.044),.018)
            slab("iron",(x,4.79,.31),(1.74,.33,.024))
            for j in range(7):
                slab("white",(x-.64+j*.21,4.79,.33),(.13,.095+.068*(j%2),.024))
        for i in range(14):
            x = (i-6.5)*4.2
            if yaw in (pi/2,-pi/2) and abs(x)>10.6:
                continue
            z = -h.rand.uniform(12,23)
            height=h.rand.uniform(4,14)
            slab("far",(x,height/2-1,z),(3.9,height,4))
            for j in range(1,int(height)-1):
                for sign in (-1,1):
                    if h.rand.random()>.51:
                        slab("white",(x+sign*.83,j,z+2.025),(.49,.28,.065))
        express_viaduct.build(h, yaw in (0,pi))
        for i in range(6):
            x=(i-2.5)*4
            slab("iron",(x,3.3,-8),(.125,8,.18))
            slab("panel",(x,6.93,-8),(4.2,.24,.35))
            slab("glow",(x,6.76,-8),(3.47,.084,.22))
            for side in (-1,1):
                spar("metal",(x,5,-8),(x+side*1.56,6.9,-8),.067)
    basis()
    # Recesses conceal carriage wrap at both ends of the viaduct.
    for side in (-1,1):
        slab("iron",(side*27,2.1,-12.86),(26,6.2,.6))
        slab("panel",(side*27,5.36,-15),(26,.39,5.15))
        slab("metal",(side*14.17,2.14,-12.51),(.28,6.2,.24))
        slab("accent",(side*14.17,4.16,-12.34),(.14,.59,.12))
    # Double dial, suspended over the arrival track. Upright chapter markers.
    for z in (-8.6,6):
        for s in (-1,1):
            spar("iron",(s*.89,7.88,z),(s*.89,11.4,z),.093)
        spar("iron",(0,6.75,z-.19),(0,6.75,z+.19),1.71,64)
        for s in (-1,1):
            arc("metal",(0,6.75,z+s*.21),1.59,.111,count=64)
            spar("white",(0,6.75,z+s*.185),(0,6.75,z+s*.23),1.48,64)
            for k in range(60):
                p=V((0,6.75,z+s*.26))
                u=X*cos(k*tau/60)+Y*sin(k*tau/60)
                spar("iron",p+u*1.39,p+u*(1.12 if k%5==0 else 1.3),.045 if k%5==0 else .018,6)
            p=V((0,6.75,z+s*.31))
            spar("iron",p,p+V((.59*s,.63,0)),.081)
            spar("iron",p,p+V((-1.01*s,.49,0)),.059)
            spar("accent",p,p+.12*s*Z,.137,12)
    batch("MidnightPlatform")
    # Streamlined locomotive with a clerestory, skirts, fluted bronze trim
    # and individually recessed lamps. Paired bogies under each carriage.
    for carriage in range(5):
        x=(carriage-2)*10.3
        slab("iron",(x,.62,0),(10.35,.43,2.78),.18)
        slab("panel",(x,2.14,0),(10,2.96,2.64),.32)
        slab("iron",(x,3.7,0),(10.12,.46,2.84),.21)
        slab("metal",(x,3.91,0),(9.61,.13,2.39),.058)
        slab("panel",(x,4.04,0),(8.72,.24,1.71),.11)
        for y in (.97,1.18,1.4,3.43):
            slab("metal",(x,y,1.325),(9.8,.063,.053))
        for j in range(8):
            u=x+(j-3.5)*1.17
            slab("metal",(u,2.57,1.34),(1.06,1.32,.084),.039)
            slab("iron",(u,2.57,1.39),(.98,1.245,.065),.031)
            slab("windows",(u,2.57,1.427),(.91,1.14,.026),.012)
            slab("iron",(u,2.88,1.46),(.96,.044,.04))
            slab("iron",(u,2.57,1.46),(.036,1.24,.04))
            slab("velvet",(u-.37,2.32,1.46),(.107,.81,.035))
        for side in (-1,1):
            u=x+side*3.38
            slab("iron",(u,.42,1),(2.2,.44,.67),.13)
            for j in (-1,1):
                w=u+j*.63
                spar("iron",(w,.21,.8),(w,.21,1.37),.52,20)
                spar("metal",(w,.21,1.36),(w,.21,1.45),.33,20)
                spar("iron",(w,.21,1.43),(w,.21,1.49),.21,12)
        if carriage==0:
            for j in range(4):
                spar("metal",(x-5,1.02+.45*j,0),(x-5.36,1.02+.45*j,0),.296,12)
                spar("glow",(x-5.36,1.02+.45*j,0),(x-5.38,1.02+.45*j,0),.231,12)
    batch("NightTrain",(0,0,-15))


def build(i):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    h.idx=6+i
    h.basis()
    h.rand=Random(1479+i)
    h.batches=defaultdict(lambda: ([],[]))
    slug,tile,iron,panel,metal,white,glow,accent,horizon,zenith,far=FINISHES[i]
    h.slug=slug
    h.PREVIEW=PREVIEW
    alt=bytes(int(c*.9) for c in bytes.fromhex(tile)).hex()
    h.mats={
        "tile":material("Satin paving",tile,.13,.38),
        "tile2":material("Satin paving shade",alt,.13,.4),
        "joint":material("Expansion joint",iron,.05,.74),
        "iron":material("Iron",iron,.28,.44,.13),
        "panel":material("Enamel",panel,.14,.39,.18),
        "metal":material("Alloy",metal,.52,.31,.22),
        "white":material("Ivory",white,.05,.53,.43),
        "glow":material("Lens",glow,.02,.41,1.2),
        "accent":material("Smelter" if i==0 else "Accent",accent,.04,.43,1.0),
        "far":material("Depth" if i==1 else "Distance",far,.01,.82,.47),
        "sky":material("Horizon",horizon,.0,.97,.77),
        "water":material("Silver scales","77dcea",.15,.41,.56),
        "reef":material("Fan coral","a34d9e",.05,.68,.4),
        "windows":material("Carriage","ffd896",.0,.61,.98),
        "velvet":material("Silk velvet","8c3147",.09,.66,.19),
    }
    h.floor()
    (foundry,tidal,express)[i]()
    bpy.ops.export_scene.gltf(filepath=str(OUT/(slug+".glb")),export_format="GLB",
                               export_texcoords=False,export_animations=False,
                               **({"export_vertex_color":"ACTIVE"} if i==1 else {}),
                               export_cameras=False,export_lights=False)
    if "--previews" in sys.argv:
        h.preview()


if __name__ == "__main__":
    if "--scratch" in sys.argv:
        OUT = PREVIEW / "scratch"
    OUT.mkdir(exist_ok=True, parents=True)
    PREVIEW.mkdir(exist_ok=True, parents=True)
    for index in ((2,) if "--express-only" in sys.argv else (1,) if "--tidal-only" in sys.argv else range(3)):
        build(index)
