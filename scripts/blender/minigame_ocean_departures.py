"""Grand Departures. Run Blender --background --python this_file [-- --preview].

Dimensions and pivots are in the stage's Y-up frame. Export one mesh per
rigid assembly, with a shared roller mesh and per-vertex enamel colours.
"""
from contextlib import contextmanager
from math import cos, sin, pi, tau, radians
from pathlib import Path
import sys
import tempfile

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/minigames/ocean_departures.glb"
OUT.parent.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
SIDES = (-1, 1)
TAGS = ("Sun", "Sail", "Anchor")
YAWS = (.9, 0, -.9)
INK, NAVY, SEA, AQUA = "102437", "194359", "107779", "40c1ac"
GOLD, EDGE, COPPER = "efad47", "ffdb86", "ac602c"
CREAM, WHITE, STEEL = "ffedc3", "fffaf0", "86acb4"
RED, BLACK, LEATHER, TAN = "ef4930", "111d2a", "552c24", "ae5930"
PAINT = ("e6432c", "079b84", "2471b9")
DARK = ("902722", "08535a", "173d74")
LAMP, LIT = "ffdf87", "64ffda"


def finish(name, metallic, roughness, glow=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = tree.nodes.get("Principled BSDF")
    attr = tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Pigment"
    tree.links.new(attr.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if glow:
        bsdf.inputs["Emission Color"].default_value = (.12, .78, .55, 1)
        bsdf.inputs["Emission Strength"].default_value = glow
    return mat


ENAMEL = finish("Marine enamel", .08, .36)
BRASS = finish("Satin brass", .53, .29)
GLASS = finish("Signal glass", .08, .22, .65)
HIDE = finish("Grained hide", 0, .57)
FINISH = {GOLD: BRASS, EDGE: BRASS, COPPER: BRASS, LIT: GLASS,
          LEATHER: HIDE, TAN: HIDE}


def point(v):
    x, y, z = v
    return x, -z, y


def pose(at=(0, 0, 0), yaw=0, tilt=0, roll=0, scale=1):
    return (Matrix.Translation(at) @ Matrix.Rotation(yaw, 4, "Y")
            @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Rotation(roll, 4, "Z")
            @ Matrix.Scale(scale, 4))


frame = Matrix.Identity(4)


@contextmanager
def local(*args, **kwargs):
    global frame
    prev = frame
    frame = prev @ pose(*args, **kwargs)
    yield
    frame = prev


class Assembly:
    def __init__(self):
        self.verts, self.faces, self.colors, self.surfaces = [], [], [], []

    def add(self, verts, faces, color, smooth=False):
        start = len(self.verts)
        self.verts.extend(point(frame @ V(p)) for p in verts)
        self.colors.extend([color] * len(verts))
        for i, face in enumerate(faces):
            self.faces.append(tuple(start + j for j in face))
            self.surfaces.append((FINISH.get(color, ENAMEL), smooth is True or i in (smooth or ())))

    def emit(self, name, at=(0, 0, 0), yaw=0):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        slots = list(dict.fromkeys(mat for mat, _ in self.surfaces))
        for mat in slots:
            mesh.materials.append(mat)
        for p, (mat, smooth) in zip(mesh.polygons, self.surfaces):
            p.material_index = slots.index(mat)
            p.use_smooth = smooth
        attr = mesh.color_attributes.new("Pigment", 'BYTE_COLOR', 'POINT')
        palette = {k: tuple(x / 255 for x in bytes.fromhex(k)) + (1,) for k in set(self.colors)}
        for c, k in zip(attr.data, self.colors):
            c.color_srgb = palette[k]
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = point(at)
        obj.rotation_euler.z = yaw
        self.__init__()
        return obj


part = Assembly()


def loft(rows, color, smooth=False, loop=False):
    n, count = len(rows[0]), len(rows)
    faces = []
    for j in range(count if loop else count - 1):
        a, b = j * n, ((j + 1) % count) * n
        for i in range(n):
            k = (i + 1) % n
            faces.append((a+i, a+k, b+k, b+i))
    sides = range(len(faces)) if smooth else False
    if not loop:
        faces.extend([tuple(reversed(range(n))), tuple(range(n*(count-1), n*count))])
    part.add([p for row in rows for p in row], faces, color, sides)


def polygon(path, z, depth, color):
    if sum(x*y2-y*x2 for (x,y),(x2,y2) in zip(path, path[1:]+path[:1])) < 0:
        path = path[::-1]
    loft([[(x, y, z+d) for x, y in path] for d in (-depth/2, depth/2)], color)


def box(at, size, color, radius=0, bevel=0, steps=4):
    """Rounded XY casting with an optional chamfer around both faces."""
    x, y, z = at
    a, b, d = (v/2 for v in size)
    if not radius:
        polygon([(x-a,y-b),(x+a,y-b),(x+a,y+b),(x-a,y+b)], z, 2*d, color)
        return
    r = min(radius, a, b)
    e = min(bevel, r*.95, d*.95)
    rows = []
    for h, inset in ([(-d,e),(-d+e,0),(d-e,0),(d,e)] if e else [(-d,0),(d,0)]):
        row = []
        for i, (u,v) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
            for j in range(steps+1):
                angle = (i+j/steps)*pi/2
                row.append((x+u*(a-r)+(r-inset)*cos(angle),
                            y+v*(b-r)+(r-inset)*sin(angle), z+h))
        rows.append(row)
    loft(rows, color)


def slab(at, size, color, r=.09, bevel=.015):
    with local(at, tilt=-pi/2):
        box((0,0,0), (size[0],size[2],size[1]), color, r, bevel)


def spin(at, axis, profile, color, n=24, loop=False):
    u = X if abs(axis.x) < .99 else Y
    v = axis.cross(u)
    rays = [u*cos(tau*i/n)+v*sin(tau*i/n) for i in range(n)]
    loft([[V(at)+axis*h+r*ray for ray in rays] for h,r in profile], color, True, loop)


def disc(at, axis, r, depth, color, n=24):
    spin(at, axis, [(-depth/2,r),(depth/2,r)], color, n)


def ring(at, axis, r, wire, color, n=40, sides=6):
    spin(at, axis, [(wire*sin(tau*i/sides), r+wire*cos(tau*i/sides))
                    for i in range(sides)], color, n, True)


def stroke(a, b, r, color, n=8):
    v = V(b)-V(a)
    w = v.normalized()
    u = w.orthogonal().normalized()
    start = [V(a)+r*(u*cos(tau*i/n)+w.cross(u)*sin(tau*i/n)) for i in range(n)]
    loft([start, [p+v for p in start]], color, True)


def arch(y, z, rx, ry, width, depth, color, n=24, start=0, span=pi):
    path = []
    for inset, order in [(0, range(n+1)), (width, reversed(range(n+1)))]:
        for i in order:
            a = start+span*i/n
            path.append(((rx-inset)*cos(a), y+(ry-inset)*sin(a)))
    polygon(path, z, depth, color)


def badge(i, at, r, tilt=0):
    """Matching raised dies. Local +Z faces the operator."""
    with local(at, tilt=tilt, scale=r):
        disc((0,0,.045), Z, 1, .09, COPPER, 40)
        disc((0,0,.099), Z, .97, .045, GOLD, 40)
        disc((0,0,.133), Z, .86, .035, INK, 40)
        disc((0,0,.158), Z, .80, .025, WHITE, 40)
        ring((0,0,.125), Z, .92, .043, EDGE, 40)
        for j in range(8):
            a = (j+.5)*tau/8
            disc((.9*cos(a),.9*sin(a),.165), Z, .026, .02, COPPER, 6)
        if i == 0:
            for j in range(12):
                with local(roll=j*pi/6):
                    polygon([(-.082,.41),(0,.76 if j%2==0 else .64),(.082,.41)], .21, .072, INK)
            disc((0,0,.203), Z, .367, .065, DARK[0], 32)
            disc((0,0,.244), Z, .306, .037, RED, 32)
            ring((0,0,.271), Z, .262, .018, GOLD, 28)
        elif i == 1:
            polygon([(-.64,-.19),(-.055,.69),(-.055,-.19)], .21, .072, SEA)
            polygon([(.035,-.19),(.035,.51),(.63,-.19)], .21, .072, NAVY)
            polygon([(-.65,-.28),(.64,-.28),(.36,-.54),(-.37,-.54)], .21, .072, INK)
            polygon([(.015,.71),(.38,.59),(.015,.52)], .21, .072, RED)
            box((0,-.372,.254),(.96,.042,.02),GOLD)
        else:
            ring((0,.506,.22), Z, .161, .072, PAINT[2], 20, 8)
            box((0,-.108,.216),(.153,.967,.085),INK,.05)
            box((0,.184,.222),(.89,.134,.098),INK,.05)
            arch(-.06,.216,.608,.555,.14,.089,INK,18,pi,pi)
            for s in SIDES:
                polygon([(s*.72,-.205),(s*.58,.035),(s*.344,-.212)],.237,.063,INK)
            disc((0,.18,.28), Z, .065, .02, GOLD, 10)


def turntable():
    spin((0,0,0), Y, [(.012,1.72),(.07,1.84),(.17,1.84),(.21,1.78),(.76,1.78),
                       (.79,1.85),(.825,1.85)], INK, 80)
    for h, r in ((.16,1.84),(.25,1.78),(.69,1.78),(.79,1.85)):
        ring((0,h,0),Y,r,.032,GOLD,80)
    for j in range(48):
        with local(yaw=j*tau/48):
            box((0,.467,1.774),(.19,.34,.044),SEA if j%2 else NAVY,.05,.009,2)
            disc((0,.466,1.808),Z,.036,.023,EDGE,8)
    part.emit("TurntableBase")
    disc((0,.865,0),Y,1.89,.075,GOLD,96)
    disc((0,.905,0),Y,1.819,.012,NAVY,96)
    for r, w, c in [(1.77,.024,EDGE),(1.45,.019,GOLD),(1.39,.009,AQUA),(.85,.025,GOLD),(.76,.012,AQUA)]:
        spin((0,0,0),Y,[(.91,r+w),(.913,r+w),(.913,r-w),(.91,r-w)],c,80,True)
    with local(tilt=-pi/2):
        for j in range(48):
            with local(roll=j*tau/48):
                box((0,1.607,.914),(.039 if j%4 else .075,.12 if j%4 else .214,.005),
                    GOLD if j%4 else EDGE)
                if not j%3:
                    polygon([(-.093,.89),(0,1.318),(.093,.89)],.914,.005,SEA)
        for s in SIDES:
            box((s*.52,0,.917),(.18,2.68,.005),STEEL,.07)
            box((s*.52,0,.919),(.024,2.59,.002),NAVY)
        polygon([(-.354,.983),(0,1.435),(.354,.983),(0,1.137)],.917,.006,LIT)
        polygon([(-.246,.77),(0,1.042),(.246,.77),(0,.863)],.917,.006,CREAM)
        for j in range(8):
            with local(roll=j*pi/4):
                polygon([(-.092,.144),(0,.69 if j%2==0 else .416),(.092,.144)],.913,.004,GOLD)
    disc((0,.915,0),Y,.179,.006,GOLD,24)
    disc((0,.919,0),Y,.102,.002,SEA,24)
    part.emit("SwitchRail")


def roller_beds():
    # Shared axles. Only this mesh is instanced and spun by the runtime.
    # Segment the shell itself so neither the collars nor the longitudinal
    # stripe need a second, coplanar surface on the rolling contact.
    for x0, x1, color in [(-.884,-.828,STEEL),(-.828,-.751,NAVY),(-.751,-.736,STEEL),
                          (-.736,-.706,CREAM),(-.706,.706,STEEL),(.706,.736,CREAM),
                          (.736,.751,STEEL),(.751,.828,NAVY),(.828,.884,STEEL)]:
        for j in range(32):
            a,b = (tau*k/32 for k in (j,j+1))
            u,v = V((0,cos(a),sin(a)))*.104, V((0,cos(b),sin(b)))*.104
            ink = "5a8393" if j%16 < 2 and x0 == -.706 else color
            part.add([u+X*x0,v+X*x0,v+X*x1,u+X*x1],[(0,1,2,3)],ink)
    for side in SIDES:
        part.add([(.884*side,.104*cos(tau*j/32),side*.104*sin(tau*j/32)) for j in range(32)],
                 [tuple(range(32))],NAVY)
    master = part.emit("RollerFeed00")
    for belt, yaw in enumerate((pi, *YAWS)):
        feed = belt == 0
        count = 21 if feed else 20
        label = "Feed" if feed else TAGS[belt-1]
        color = SEA if feed else PAINT[belt-1]
        for j in range(count):
            obj = master if feed and not j else master.copy()
            if obj != master:
                bpy.context.collection.objects.link(obj)
            obj.name = f"Roller{label}{j:02}"
            obj.location = point(pose(yaw=yaw) @ V((0,.816,-2.01-.22*j)))
            obj.rotation_euler.z = yaw
        end = 6.52 if feed else 6.3
        with local(yaw=yaw):
            mid, length = -(1.905+end)/2, end-1.905
            slab((0,.594,mid),(1.777,.222,length),INK,.055)
            for s in SIDES:
                for z in (2.415,4.28,6.022):
                    slab((s*.738,.085,-z),(.404,.147,.51),NAVY)
                    slab((s*.738,.336,-z),(.286,.424,.35),SEA)
                    slab((s*.738,.162,-z),(.321,.049,.39),GOLD)
                x = s*.944
                for y,h,w,c in ((.607,.382,.162,NAVY),(.48,.051,.177,GOLD),
                                (.644,.141,.173,color),(.863,.19,.149,GOLD),(.962,.032,.105,EDGE)):
                    slab((x,y,-(2.14+end)/2),(w,h,end-2.14),c,.044,.009)
                stop = 6.45 if feed else 4.77
                for j in range(7 if feed else 5):
                    z = -(2.205+(stop-2.205)*j/(6 if feed else 4))
                    disc((x,1.024,z),Y,.047,.139,COPPER,10)
                    disc((x,1.049,z),Y,.063,.04,EDGE,10)
                    disc((x,1.108,z),Y,.057,.049,GOLD,12)
                stroke((x,1.098,-2.205),(x,1.098,-stop),.042,GOLD,12)
                if not feed:
                    for j in range(5):
                        slab((x,.987,-2.445-.514*j),(.084,.016,.377),INK,.035,.004)
    part.emit("BrassConveyors")
    for i, yaw in enumerate(YAWS):
        for s in SIDES:
            for j in range(5):
                slab((s*.944,1.002,-2.445-.514*j),(.078,.014,.359),LIT,.034,.004)
        part.emit("LaneLight"+TAGS[i],yaw=yaw)


def portal(i):
    color, dark = PAINT[i], DARK[i]
    # 2.10 m throat with a low cambered lintel above the raised handle.
    box((0,1.62,-6.477),(2.708,2.35,.167),INK,.15,.034)
    slab((0,2.707,-5.64),(2.903,.117,1.824),dark,.19,.036)
    slab((0,2.786,-5.64),(2.829,.043,1.747),GOLD,.156)
    slab((0,2.826,-5.64),(2.699,.041,1.62),color,.154)
    for s in SIDES:
        x = s*1.248
        slab((x,1.34,-5.64),(.396,2.653,1.636),color,.124,.038)
        for y, h, w, c in ((.102,.172,.52,INK),(.206,.054,.504,GOLD),
                           (.411,.35,.449,dark),(.599,.056,.454,EDGE),
                           (2.343,.085,.441,GOLD),(2.412,.065,.488,EDGE)):
            slab((x,y,-5.64),(w,h,1.748),c,.087,.014)
        box((x,1.464,-4.808),(.288,1.592,.097),dark,.122,.025)
        for off in (-.081,0,.081):
            stroke((x+off,.79,-4.748),(x+off,2.131,-4.748),.024,GOLD)
        for y in (.78,2.14):
            disc((x,y,-4.741),Z,.087,.05,GOLD,16)
            disc((x,y,-4.705),Z,.055,.036,LAMP,16)
        with local((s*1.449,1.485,-5.64),yaw=s*pi/2):
            box((0,0,0),(1.29,1.456,.066),GOLD,.172,.014)
            box((0,0,.041),(1.201,1.368,.045),dark,.135,.012)
            for j in range(3):
                y = -.398+j*.145
                polygon([(-.454,y),(-.34,y-.064),(.34,y-.064),(.454,y)],.074,.025,GOLD)
            badge(i,(0,.288,.074),.394)
    arch(2.44,-5.641,1.458,.413,.21,1.774,color)
    arch(2.44,-4.744,1.47,.416,.049,.086,GOLD)
    arch(2.44,-4.716,1.336,.337,.026,.069,EDGE)
    arch(2.44,-4.717,1.117,.25,.044,.076,GOLD)
    for j in range(11):
        a = pi*(j+1)/12
        disc((1.223*cos(a),2.44+.28*sin(a),-4.691),Z,.027,.036,LAMP,10)
    # A roller blind descends behind the arch after the trailing edge passes.
    box((0,2.665,-4.897),(2.108,.123,.148),INK)
    slab((0,2.846,-5.64),(2.242,.104,.49),COPPER)
    with local((0,3.48,-5.64), yaw=-YAWS[i]*.71, tilt=-.23):
        for z,w,h,d,r,c in ((0,3.419,1.209,.278,.321,COPPER),(.091,3.374,1.175,.168,.311,GOLD),
                            (.173,3.239,1.09,.087,.265,INK),(.219,3.12,.993,.035,.215,color),
                            (.238,3.053,.932,.033,.195,INK)):
            box((0,0,z),(w,h,d),c,r,min(.034,d*.32),6)
        badge(i,(-1.017,0,.262),.503)
        for s in SIDES:
            box((.472,s*.36,.267),(1.623,.033,.024),GOLD,.015)
            for x in (-.394,1.338):
                with local((x,s*.36,.274),roll=pi/4):
                    box((0,0,0),(.077,.077,.027),EDGE)
        for x in (-1.59,1.59):
            disc((x,0,.224),Z,.041,.032,EDGE,10)
    part.emit("Chute"+TAGS[i],yaw=YAWS[i])
    box((0,-.5,0),(2.095,1,.052),dark)
    for s in SIDES:
        for dx in (.882,.98):
            box((s*dx,-.5,.03),(.034,1,.016),GOLD)
    part.emit("Blind"+TAGS[i], pose(yaw=YAWS[i]) @ V((0,2.61,-4.911)),YAWS[i]).scale.z = .012
    box((0,0,0),(2.097,.065,.072),GOLD,.026,.009)
    part.emit("Hem"+TAGS[i], pose(yaw=YAWS[i]) @ V((0,2.598,-4.911)),YAWS[i])


def luggage(i):
    c, dark = PAINT[i], DARK[i]
    # Two continuous runners bridge the 220 mm roller pitch. Origin = sole.
    for s in SIDES:
        box((s*.52,.062,0),(.157,.124,.58),BLACK,.031,.012)
        box((s*.52,.102,0),(.183,.058,.61),COPPER,.022,.009)
    box((0,.678,0),(1.541,1.146,.706),dark,.155,.058,6)
    for s in SIDES:
        with local((0,.678,0),yaw=pi if s<0 else 0):
            box((0,0,.18),(1.561,1.142,.347),c,.161,.044,6)
            box((0,0,.359),(1.414,1.003,.035),dark,.136,.012)
            box((0,0,.375),(1.37,.952,.026),c,.112,.008)
            for side in SIDES:
                x = side*.554
                box((x,0,.386),(.151,1.087,.047),LEATHER,.051,.01)
                for k in SIDES:
                    box((x+k*.054,0,.41),(.01,1.01,.008),TAN)
                    for j in range(9):
                        box((x+k*.051,j*.109-.432,.416),(.009,.047,.007),CREAM)
                for end in SIDES:
                    # Rolled brass corner guards over the welt.
                    with local((side*.653,end*.448,.322),roll=0):
                        box((0,0,0),(.269,.255,.151),GOLD,.078,.024)
                        box((0,0,.078),(.193,.178,.018),COPPER,.061,.007)
                        disc((0,0,.094),Z,.046,.025,EDGE,10)
                box((x,-.067,.424),(.21,.19,.033),GOLD,.034,.008)
                box((x,-.067,.444),(.138,.115,.016),LEATHER,.016)
                box((x,-.046,.46),(.022,.114,.014),EDGE)
                disc((x,.197,.421),Z,.034,.021,GOLD,10)
            if s > 0:
                badge(i,(0,0,.388),.461)
            else:
                box((0,.006,.399),(.616,.313,.046),LEATHER,.052,.012)
                box((0,.006,.428),(.54,.239,.027),CREAM,.031,.006)
                for y,w in ((.048,.407),(-.036,.286)):
                    box((0,y,.447),(w,.025,.014),NAVY)
    box((0,.678,0),(1.583,1.157,.098),GOLD,.155,.018,6)
    box((0,.678,0),(1.594,1.171,.038),COPPER,.159,.007,6)
    for s in SIDES:
        slab((s*.554,1.245,0),(.145,.053,.689),LEATHER,.032,.011)
        slab((s*.554,1.279,0),(.18,.045,.194),GOLD,.038,.01)
        slab((s*.257,1.267,0),(.174,.052,.198),GOLD,.043,.011)
        disc((s*.257,1.344,0),Y,.045,.122,COPPER,12)
        disc((s*.257,1.395,0),Y,.061,.044,EDGE,12)
    box((0,1.434,0),(.626,.124,.152),LEATHER,.058,.024)
    for j in range(7):
        disc(((j-3)*.056,1.435,0),X,.081,.041,TAN,12)
    obj = part.emit("Case"+TAGS[i], ((0,.92,4.45),(-3.32,.54,3.45),(0,.92,0))[i])
    if i == 1:
        obj.scale = (.81,)*3


def console():
    for y,h,w,d,c in ((.085,.141,2.64,1.942,INK),(.175,.06,2.596,1.889,GOLD),
                      (.57,.74,2.445,1.747,SEA),(.88,.065,2.547,1.82,COPPER),
                      (.967,.142,2.748,2.042,GOLD),(1.07,.08,2.655,1.96,NAVY),
                      (1.117,.017,2.504,1.832,INK)):
        slab((0,y,0),(w,h,d),c,.218,.027)
    for s in SIDES:
        for x in (.782,.931,1.083):
            stroke((s*x,.198,.872),(s*x,.876,.872),.037,GOLD)
        for x in (-1.112,1.112):
            disc((x,1.136,s*.728),Y,.044,.021,EDGE,10)
        with local((s*.791,1.14,.533),tilt=-pi/2):
            disc((0,0,0),Z,.293,.072,GOLD,32)
            disc((0,0,.044),Z,.257,.025,CREAM,32)
            arch(0,.067,.217,.217,.022,.016,RED,9,.09,.77)
            for j in range(11):
                with local(roll=(j-5)*.35):
                    box((0,.182,.082),(.018,.066 if j%2==0 else .04,.017),INK)
            with local(roll=.86*s):
                polygon([(-.029,-.07),(0,.183),(.029,-.07)],.104,.021,RED)
            disc((0,0,.119),Z,.04,.017,NAVY,12)
        badge(0 if s<0 else 2,(s*.89,1.13,-.168),.294,-pi/2)
        for j in range(3):
            box((s*(.428+.109*j),1.142,-.123),(.06,.022,.076),GOLD)
    badge(1,(0,1.13,-.643),.239,-pi/2)
    box((0,.514,.88),(1.328,.494,.098),GOLD,.148,.019)
    box((0,.514,.941),(1.198,.392,.045),INK,.127,.013)
    for s in SIDES:
        for j in range(3):
            box((s*(.339-j*.041),.59-.071*j,.97),(.381-.086*j,.04,.032),EDGE)
    badge(2,(0,.518,.979),.201)
    # The shaft emerges from a spherical joint; no part of the rotating ball
    # extends below 1.15, above the solid top of the operator's desk.
    spin((0,0,0),Y,[(1.126,.369),(1.176,.369),(1.176,.175),(1.126,.175)],COPPER,40,True)
    disc((0,1.138,0),Y,.175,.024,INK,32)
    ring((0,1.185,0),Y,.326,.039,GOLD,40)
    spin((0,0,0),Y,[(1.171,.305),(1.24,.25),(1.288,.222),(1.288,.177),
                     (1.211,.175),(1.171,.17)],NAVY,40,True)
    ring((0,1.289,0),Y,.206,.019,EDGE)
    part.emit("BaggageSorterDesk",(3.25,0,3.62))
    spin((0,0,0),Y,[(.155*sin(j*pi/16),.155*cos(j*pi/16)) for j in range(-7,8)],STEEL,28)
    spin((0,0,0),Y,[(.127,.086),(.224,.096),(.296,.063),(.81,.073),(.96,.121)],GOLD,20)
    for h in (.25,.773,.842,.916):
        ring((0,h,0),Y,.092,.018,COPPER,20)
    spin((0,0,0),Y,[(.924,.113),(.977,.16),(1.032,.197),(1.18,.244),
                    (1.28,.238),(1.368,.198),(1.409,.142)],RED,32)
    for h,r in ((.973,.164),(1.18,.245),(1.392,.172)):
        ring((0,h,0),Y,r,.016,GOLD,32)
    disc((0,1.417,0),Y,.142,.038,GOLD)
    disc((0,1.441,0),Y,.105,.022,CREAM)
    part.emit("RoutingLever",(3.25,1.31,3.62))


def porter_cart():
    for s in SIDES:
        for t in SIDES:
            disc((s*.901,.195,t*.546),X,.19,.151,BLACK)
            disc((s*.981,.195,t*.546),X,.121,.035,GOLD)
            disc((s*1.01,.195,t*.546),X,.067,.033,NAVY)
        disc((s*.965,.93,-.621),Y,.042,1.02,GOLD,12)
        disc((s*.965,1.439,-.621),Y,.062,.077,EDGE,12)
    stroke((-.965,1.439,-.621),(.965,1.439,-.621),.048,GOLD)
    disc((0,1.439,-.621),X,.077,.844,LEATHER,12)
    slab((0,.418,0),(2.48,.18,1.665),SEA,.215,.033)
    slab((0,.508,0),(2.49,.049,1.684),GOLD,.198,.011)
    slab((0,.534,0),(2.31,.012,1.516),NAVY,.18,.004)
    box((0,.411,.842),(1.093,.378,.081),GOLD,.123,.014)
    box((0,.411,.891),(1.021,.301,.041),INK,.098,.009)
    part.emit("PorterCart",(-3.32,0,3.45))


def preview():
    # Proof on the same sightline with one case per stage of the journey.
    scene = bpy.context.scene
    bpy.ops.object.text_add(location=point((-3.32,.411,4.377)),rotation=(pi/2,0,0))
    label = bpy.context.object.data
    label.body, label.size, label.align_x, label.align_y = "NEXT", .254, "CENTER", "CENTER"
    scene.objects["RoutingLever"].rotation_euler.y = -.64
    for tag in ("Sail","Anchor"):
        scene.objects["LaneLight"+tag].hide_render = True
    for i, tag in enumerate(TAGS):
        bpy.ops.object.text_add()
        text = bpy.context.object
        text.data.body = "AWD"[i]+"  "+tag.upper()
        text.data.align_x = "CENTER"
        text.data.align_y = "CENTER"
        text.data.size = .295
        text.data.extrude = .002
        yaw = YAWS[i]
        text.location = point(pose(yaw=yaw) @ pose((0,3.48,-5.64),-yaw*.71,-.23) @ V((.51,0,.284)))
        text.rotation_euler = (pi/2-.23,0,yaw*.29)
    bpy.ops.mesh.primitive_plane_add(size=80)
    floor = bpy.context.object
    mat = bpy.data.materials.new("Proof ground")
    mat.diffuse_color=(.092,.154,.194,1)
    floor.data.materials.append(mat)
    bpy.ops.object.camera_add(location=point((0,8.85,13.8)))
    camera = scene.camera = bpy.context.object
    camera.rotation_euler = (V(point((0,1.45,-.15)))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.lens = 29
    for loc,watt,size in [((-5,-5,10),1750,7),((6,-1,6),880,5),((0,6,8),1180,6)]:
        bpy.ops.object.light_add(type="AREA",location=loc)
        lamp = bpy.context.object
        lamp.rotation_euler = (-lamp.location).to_track_quat('-Z','Y').to_euler()
        lamp.data.energy = watt
        lamp.data.shape = 'DISK'
        lamp.data.size = size
    scene.world = bpy.data.worlds.new("Skylight")
    scene.world.color = (.54,.66,.77)
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 6
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1536, 1000
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(Path(tempfile.gettempdir()) / "ocean_departures_proof.png")
    bpy.ops.render.render(write_still=True)


turntable()
roller_beds()
for index in range(3):
    portal(index)
    luggage(index)
console()
porter_cart()
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                          export_vertex_color="ACTIVE", export_animations=False,
                          export_cameras=False, export_lights=False)
print("Grand Departures", OUT, OUT.stat().st_size, "bytes")
if "--preview" in sys.argv:
    preview()
