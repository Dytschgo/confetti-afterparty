"""Build three north-wall stories. Run Blender --background --factory-startup
--python-exit-code 1 --python scripts/blender/tour_stories.py [-- --preview]
All new solids stay beyond the 24 x 20 m play field. Coordinates are Godot metres.
"""
from collections import defaultdict
from math import cos, sin, pi, tau
from pathlib import Path
import sys

import bpy
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import contract_halls as hall
from contract_halls import slab, spar, arc, basis, gem, add
from prop_mesh import point, material

BAY = 26 / 7
OUT = hall.OUT
PICS = hall.ROOT / "evidence" / "story-bays"
X, Y, Z = hall.X, hall.Y, hall.Z


def plinth(x, top, width=2.78):
    basis(0,(x,0,-10.78))
    slab("base",(0,top/2,.305),(width,top-.02,.50),.063)
    for y in (.085,top-.064,top):
        slab("brass",(0,y,.305),(width+.04,.028,.536),.012)
    for i in (-1,0,1):
        u = i*width*.308
        slab("brass",(u,top/2,.562),(width*.285,top*.58,.024),.009)
        slab("panel",(u,top/2,.579),(width*.27,top*.52,.02),.008)
        slab("ivory",(u,top*.61,.598),(.17,.023,.023))
    slab("ivory",(0,top+.042,.306),(width+.09,.062,.61),.024)


def pipe_organ():
    plinth(-BAY,1.01)
    # A two-rank organ with a little open score, rest and raised black keys.
    slab("base",(0,2.0,.136),(2.7,1.9,.11),.04)
    for sign in (-1,1):
        x=sign*1.297
        slab("panel",(x,2.57,.24),(.18,3.04,.32),.04)
        for y in (1.23,3.88,4.08):
            slab("brass",(x,y,.24),(.247,.079,.38),.026)
        gem("lamp",(x,4.29,.24),.11,1.52)
    for i in range(-9,10):
        x=i*.125
        y=3.35+.67*cos(i*.747)+.33*cos(i*.325)
        y=max(y,3.07)
        spar("brass",(x,1.40,.265),(x,y,.265),.058,12)
        spar("lamp",(x,y-.108,.265),(x,y-.064,.265),.061,12)
        spar("base",(x,y-.042,.265),(x,y+.017,.265),.045,10)
        slab("base",(x,2.12+.055*abs(i),.323),(.068,.104,.012))
        slab("ivory",(x,2.16+.055*abs(i),.329),(.068,.013,.012))
    for y in (1.11,1.45):
        slab("base",(0,y,.42),(2.53,.116,.47),.031)
        slab("brass",(0,y,.661),(2.49,.029,.019))
    for i in range(35):
        x=(i-17)*.062
        slab("ivory",(x,1.204,.51),(.059,.068,.296))
        if i%7 in [0,1,3,4,5]:
            slab("base",(x+.031,1.266,.478),(.031,.064,.166))
    slab("panel",(0,1.784,.428),(1.0,.55,.059),.021)
    for sign in (-1,1):
        slab("ivory",(sign*.211,1.793,.466),(.409,.439,.017))
        for j in range(7):
            slab("base",(sign*.21,1.651+j*.045,.479),(.322,.005,.01))
            for k in range(2):
                slab("base",(sign*(.088+.201*k+.035*cos(j)),1.666+j*.045,.479),(.02,.025,.01))


def coupe(x,y,z):
    spar("ivory",(x,y,z),(x,y+.017,z),.067,10)
    spar("brass",(x,y+.018,z),(x,y+.144,z),.011,6)
    spar("ivory",(x,y+.143,z),(x,y+.207,z),.023,10,.106)
    spar("lamp",(x,y+.207,z),(x,y+.228,z),.105,10,.109)


def champagne():
    plinth(BAY,1.25,2.54)
    # Backlit fan screen, chiffon trim and a five-tier coupe pyramid.
    for sign in (-1,1):
        x=sign*1.224
        spar("brass",(x,1.30,.152),(x,3.17,.152),.045)
        spar("lamp",(x,1.63,.152),(x,2.91,.152),.059)
    for radius,m in ((1.224,"brass"),(1.132,"lamp")):
        arc(m,(0,3.17,.152),radius,.041,0,pi,count=32)
    for i in range(-7,8):
        angle=i*.174
        end=(1.11*sin(angle),3.17+1.11*cos(angle),.152)
        spar("brass",(0,1.70,.152),end,.017,6)
        gem("lamp",end,.048)
    for j in range(5):
        for i in range(5-j):
            coupe((i-(4-j)/2)*.228,1.323+j*.228,.455)
    for x in (-.862,.804,1.025):
        h=.462 if x<1 else .321
        spar("base",(x,1.326,.45),(x,1.326+h,.45),.09,12)
        spar("base",(x,1.326+h,.45),(x,1.425+h,.45),.09,12,.035)
        spar("brass",(x,1.425+h,.45),(x,1.60+h,.45),.036,10)
        spar("ivory",(x,1.407,.45),(x,1.562,.45),.092,12)


def bloom(root, size, variant):
    # Each petal is a folded, double-sided blade lit along its ridge.
    for j in range(8):
        angle=j*tau/8+variant
        u = X*cos(angle)+Y*sin(angle)
        v = X*sin(angle)-Y*cos(angle)
        reach = u*size*(1.0-.13*(j%2))
        mid=root+reach*.54
        w=v*size*.234
        tip=root+reach+Z*.022
        ridge=mid+Z*.089
        verts=[root,mid-w,ridge,tip,mid+w]
        faces=[(0,1,2),(2,1,3),(2,3,4),(2,4,0)]
        add("ivory" if j%2 else "petal",verts,faces)
    spar("brass",root,root+Z*.091,size*.207,10)
    spar("lamp",root+Z*.09,root+Z*.125,size*.16,10)


def greenhouse(side):
    plinth(side*BAY,.66,2.68)
    for i in range(3):
        x=(i-1)*.862
        height=(2.27,3.73,2.86)[i if side>0 else 2-i]
        for off in (-.399,.399):
            spar("brass",(x+off,.74,.141),(x+off,height,.141),.026,8)
        arc("brass",(x,height,.141),.399,.026,0,pi,count=16)
        arc("lamp",(x,height,.141),.34,.017,0,pi,count=16)
        spar("panel",(x,.731,.354),(x,1.09,.354),.154,12,.277)
        spar("brass",(x,1.09,.354),(x,1.164,.354),.291,12)
        root = V((x,1.143,.357))
        for j in range(7):
            end = V((x+.239*cos(j*3.37),1.49+(j%4)*.172,.381+.155*sin(j*2.53)))
            mid = root.lerp(end,.61)+Y*.064
            verts=[root,mid-X*.089,mid+Z*.05,end,mid+X*.089]
            fs=[(0,2,1),(1,2,3),(3,2,4),(4,2,0)]
            add("leaf" if j%2 else "panel",verts,fs)
        tip = V((x,height-.036,.34))
        spar("leaf",root,tip,.027)
        bloom(tip,.352,side*i)
        if i==1:
            for s in (-1,1):
                off = V((x+.42*s,height-1.09+.32*s*side,.46))
                spar("leaf",root.lerp(tip,.28),off,.022,6)
                bloom(off,.274,s)


def luggage(x,y,z,w,h,tone):
    slab(tone,(x,y+h/2,z),(w,h,.36),.049)
    for side in (-1,1):
        sx=x+w*.327*side
        slab("brass",(sx,y+h/2,z+.183),(.053,h,.016))
        slab("brass",(sx,y+h+.006,z),(.053,.022,.355))
        slab("ivory",(sx,y+h*.74,z+.192),(.092,.065,.024))
        slab("brass",(x+.124*side,y+h+.044,z),(.033,.094,.032))
    slab("base",(x,y+h+.082,z),(.281,.039,.049),.013)


def ferry():
    plinth(-BAY,.33)
    for sign in (-1,1):
        x=sign*.68
        for j,h in enumerate((.45,.44,.378)):
            if sign==1 and j>0:
                continue
            luggage(x+.068*cos(j*2.4),.403+.562*j,.35,1.12-.142*j,h,("panel","petal","base")[j])
    # A wall-mounted life ring above the last unclaimed trunk.
    c=V((.714,1.741,.304))
    for j in range(8):
        arc("petal" if j%2 else "ivory",c,.435,.139,j*tau/8,(j+1)*tau/8,count=6)
    arc("brass",c,.607,.019)
    for d in (-1,1):
        spar("base",c+X*(.421*d),c+X*(.421*d)-Z*.13,.066)
    # A semaphore clock and a vintage flip-board show a missed departure.
    plinth(BAY,.997)
    slab("base",(0,2.003,.225),(2.73,1.796,.22),.052)
    for i,code in enumerate(("18 30","20 45","23 50")):
        y=2.552-.529*i
        for j,c in enumerate(code):
            x=(j-2)*.422
            if c==" ":
                for off in (-.096,.096):
                    gem("lamp",(0,y+off,.372),.034)
                continue
            slab("panel",(x,y,.35),(.366,.462,.061),.022)
            for flag,(dx,dy) in zip(("02356789","01234789","013456789","0235689","0268","045689","2345689"),
                                    ((0,1),(1,.5),(1,-.5),(0,-1),(-1,-.5),(-1,.5),(0,0))):
                if c in flag:
                    slab("lamp",(x+dx*.099,y+dy*.161,.389),(.196 if dx==0 else .028,.028 if dx==0 else .136,.022))
        for s in (-1,1):
            spar("petal" if i==2 else "ivory",(1.19*s,y,.327),(1.19*s,y,.399),.066,10)
    spar("brass",(0,2.89,.25),(0,3.112,.25),.097)
    c=V((0,3.673,.252))
    spar("base",c-Z*.11,c+Z*.06,.635,40)
    arc("brass",c+Z*.065,.602,.045)
    for i in range(12):
        a=i*tau/12
        u=X*cos(a)+Y*sin(a)
        spar("ivory",c+.475*u+.085*Z,c+.55*u+.085*Z,.021,6)
    for x,y in ((.134,.312),(-.43,.034)):
        spar("lamp",c+.092*Z,c+V((x,y,.092)),.027)
    gem("petal",c+.114*Z,.055)


def validate_and_render(slug,model):
    verts = [v.co for v in model.data.vertices]
    assert min(v.y for v in verts)>10.035, (slug,min(v.y for v in verts))
    assert min(v.z for v in verts)>=0
    mesh=BVHTree.FromPolygons(verts,[p.vertices for p in model.data.polygons])
    bpy.ops.import_scene.gltf(filepath=str(OUT/(slug+".glb")))
    for other in bpy.context.scene.objects:
        if other==model or other.type!="MESH":
            continue
        bvh=BVHTree.FromPolygons([other.matrix_world@v.co for v in other.data.vertices],
                                  [p.vertices for p in other.data.polygons])
        overlap=mesh.overlap(bvh)
        assert not overlap, (slug,other.name,len(overlap),[tuple(round(v,3) for v in verts[i]) for i in model.data.polygons[overlap[0][0]].vertices])
    print("CLEAR",slug,min(v.y for v in verts)-10,flush=True)
    if "--preview" not in sys.argv:
        return
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.samples=3
    scene.cycles.use_denoising=True
    scene.render.threads_mode="FIXED"
    scene.render.threads=4
    scene.render.resolution_x=960
    scene.render.resolution_y=520
    scene.render.resolution_percentage=100
    scene.world=bpy.data.worlds.new("Gallery")
    scene.world.color=(.7,.6,.48)
    scene.view_settings.view_transform="Standard"
    light=bpy.data.lights.new("Fill","AREA")
    light.energy=1120
    light.shape="RECTANGLE"
    light.size=9
    light.size_y=2
    source=bpy.data.objects.new("Fill",light)
    scene.collection.objects.link(source)
    source.location=point((0,5,-6))
    camera=bpy.data.cameras.new("Lens")
    camera.lens=18
    eye=bpy.data.objects.new("Gallery eye",camera)
    scene.collection.objects.link(eye)
    scene.camera=eye
    PICS.mkdir(parents=True,exist_ok=True)
    for side in (-1,1):
        eye.location=point((side*BAY,2.18,-5.96))
        eye.rotation_euler=(pi/2,0,0)
        scene.render.filepath=str(PICS/f"{slug}-{side}.png")
        bpy.ops.render.render(write_still=True)


def build(index):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    slug=hall.PALETTES[index][0]
    hall.slug=slug+"Story"
    hall.batches=defaultdict(lambda: ([],[]))
    base,panel,brass,ivory,lamp,petal,leaf=[
        ("301d35","923847","efaf5b","ffe2af","ffd884","b84a62","579346"),
        ("122f43","12615d","d7ab65","e3ffea","ffe889","fa8f87","4ec094"),
        ("102437","146382","d89451","ffebc2","7ef3ff","fd6642","59b781")
    ][index]
    hall.mats={
        "base":material("Night enamel",base,.23,.43),
        "panel":material("Polished lacquer",panel,.21,.3),
        "brass":material("Brushed brass",brass,.48,.34,.17),
        "ivory":material("Porcelain",ivory,.06,.43,.23),
        "lamp":material("Cabinet lamp",lamp,.11,.34,1.13),
        "petal":material("Coral",petal,.07,.48,.16),
        "leaf":material("Jade",leaf,.04,.5,.13),
    }
    if index==0:
        pipe_organ()
        champagne()
    elif index==1:
        for sign in (-1,1):
            greenhouse(sign)
    else:
        ferry()
    hall.finish()
    model=bpy.context.object
    validate_and_render(slug,model)
    bpy.ops.object.select_all(action="DESELECT")
    model.select_set(True)
    bpy.context.view_layer.objects.active=model
    bpy.ops.export_scene.gltf(filepath=str(OUT/(slug+"-story.glb")),export_format="GLB",use_selection=True,
        export_texcoords=False,export_animations=False,export_lights=False,export_cameras=False)


if __name__=="__main__":
    for index in range(3):
        build(index)

