"""Sculpt the Foundry, Orbital and Aurora hero assets in Godot metres (+Y up, +Z front).

Run with Blender --background --factory-startup --python this_file.py.
Each independent pivot becomes one mesh with a small shared material palette.
"""
import sys
from math import cos, sin, pi, tau
from pathlib import Path

import bpy
from mathutils import Vector, noise

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "assets" / "props" / "rebuild"
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
from prop_mesh import material, mesh, point


def v(x=0, y=0, z=0):
    return Vector((x, y, z))


O, X, Y, Z = v(), v(1), v(0, 1), v(0, 0, 1)
gold = material("Rolled brass", "fbb44a", .63, .24, .21)
edge = material("Champagne", "ffe5a2", .54, .19, .34)
copper = material("Spun copper", "dc6335", .59, .27, .16)
ink = material("Midnight lacquer", "142542", .39, .26, .10)
jade = material("Bottle green", "116263", .42, .22, .13)
steel = material("Honed steel", "889bb1", .63, .24, .12)
yellow = material("Saffron enamel", "ffaa11", .36, .27, .19)
cream = material("Porcelain", "ffefd7", .28, .21, .08)
fire = material("Hot amber", "ff7315", .1, .22, 1.65)
light = material("Opaline", "ffdb86", .08, .21, 1.45)
aqua = material("Plasma", "59faff", .12, .15, 1.5)
blue = material("Sapphire", "1286db", .44, .14, .37)
ruby = material("Rose garnet", "ff4770", .31, .23, .28)

# Foundry rock, hot metal and Murano colours.
basalt = material("Vault basalt", "4a3350", .08, .82, .07)
basalt_warm = material("Heat-struck basalt", "7a3b40", .1, .7, .16)
molten = material("Molten gold", "ff8a12", .1, .25, 2.2)
pour = material("Pouring gold", "ffc83c", .1, .22, 2.6)
marble = material("Casting marble", "f6dcb4", .12, .2, .12)
glow_low = material("Window hearth", "ffc56c", .0, .5, 1.35)
glow_mid = material("Window amber", "f28a38", .0, .5, .9)
glow_high = material("Window umber", "a2462c", .0, .5, .55)
g_aqua = material("Murano aqua", "18c8dc", .3, .09, .55)
g_rose = material("Murano rose", "f02c7a", .3, .09, .5)
g_indigo = material("Murano indigo", "5e55f0", .3, .09, .6)
g_honey = material("Murano honey", "ffa014", .3, .09, .55)
g_mint = material("Murano mint", "2fe0a4", .3, .09, .5)

# Celestial joinery, garden and glazing.
dome_copper = material("Observatory copper", "b9643e", .68, .27, .1)
cedar = material("Gallery cedar", "8a4a3c", .15, .45, .08)
walnut = material("Alcove walnut", "3c2130", .1, .6, .06)
velvet = material("Claret velvet", "a81c4c", .0, .85, .16)
coral = material("Racer coral", "ff7a2e", .25, .24, .2)
pearl = material("Gate pearl", "d9e6f4", .42, .24, .13)
thruster = material("Thruster ember", "ff8420", .0, .3, 2.6)
rock = material("Sky rock", "4b3470", .05, .85, .09)
rock_lit = material("Sky rock edge", "7c4f98", .05, .75, .16)
turf = material("Terrace moss", "2c6a62", .0, .8, .1)
bloom = material("Blossom pink", "ff6fc4", .05, .55, .55)
bloom_deep = material("Blossom violet", "c06cff", .05, .55, .5)
bloom_pale = material("Blossom petal", "ffc4e6", .05, .55, .45)
bark = material("Wisteria bark", "8c5a5c", .15, .6, .08)

# Aurora furnace and luggage.
ember_deep = material("Furnace ember", "c8380a", .0, .5, 1.25)
ember_core = material("Furnace heart", "ffe9ae", .0, .3, 2.8)
wine = material("Sleeper burgundy", "7c1f3c", .2, .4, .12)
trunk_teal = material("Trunk teal", "17655f", .2, .42, .12)
leather = material("Trunk leather", "a8602e", .1, .5, .08)
ice_shell = material("Glacier shell", "4fd8ee", .1, .12, .3)
alpine = material("Alpine stone", "2c4478", .0, .9, .05)


def clear_glass(name, rgb, alpha, emission):
    result = material(name, rgb, .2, .08, emission)
    result.node_tree.nodes.get("Principled BSDF").inputs["Alpha"].default_value = alpha
    result.surface_render_method = "BLENDED"
    return result


skylight = clear_glass("Observatory glazing", "58b8ff", .3, .35)

vertices, faces, finishes = [], [], []


def add(points, polygons, paint):
    offset = len(vertices)
    vertices.extend(points)
    for polygon in polygons:
        faces.append(tuple(offset + index for index in polygon))
        finishes.append(paint)


def commit(name, origin=O, crease=.65):
    palette = list(dict.fromkeys(finishes))
    obj = mesh(name, [p - origin for p in vertices], faces, palette[0], smooth=True)
    obj.location = point(origin)
    for paint in palette[1:]:
        obj.data.materials.append(paint)
    obj.data.polygons.foreach_set("material_index", [palette.index(p) for p in finishes])
    obj.data.set_sharp_from_angle(angle=crease)
    assert not obj.data.validate(), name
    vertices.clear()
    faces.clear()
    finishes.clear()
    return obj


def export(name):
    assert not vertices
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + ".glb")), export_format="GLB",
        export_yup=True, export_materials="EXPORT", export_normals=True,
        export_texcoords=False, export_animations=False, export_cameras=False, export_lights=False)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()


def radial(angle, u=X, w=Y):
    return u*cos(angle) + w*sin(angle)


def sweep(rows, paint, closed=False, caps=True):
    n = len(rows[0])
    count = len(rows)
    polys = []
    for j in range(count if closed else count-1):
        k = (j+1) % count
        for i in range(n):
            h = (i+1) % n
            polys.append((j*n+i, j*n+h, k*n+h, k*n+i))
    if caps and not closed:
        polys += [tuple(reversed(range(n))), tuple(range((count-1)*n, count*n))]
    add([p for row in rows for p in row], polys, paint)


def turn(c, axis, profile, paint, n=28, closed=False):
    axis = axis.normalized()
    u = axis.orthogonal().normalized()
    rays = [radial(tau*i/n, u, axis.cross(u)) for i in range(n)]
    sweep([[c + axis*h + ray*r for ray in rays] for h, r in profile], paint, closed)


def disk(c, r, h, paint, axis=Y, n=24):
    bevel = min(h*.24, r*.08, .037)
    a = h*.5
    turn(c, axis, [(-a, r-bevel), (-a+bevel, r), (a-bevel, r), (a, r-bevel)], paint, n)


def rod(a, b, r, paint, n=8):
    turn(a, b-a, [(0, r), ((b-a).length, r)], paint, n)


def ring(c, r, wire, paint, axis=Z, n=48):
    turn(c, axis, [(wire*sin(i*tau/6), r+wire*cos(i*tau/6)) for i in range(6)], paint, n, True)


def sphere(c, r, paint, axis=Y, stretch=1, n=18):
    turn(c, axis, [(stretch*r*sin(i*pi/10), r*cos(i*pi/10)) for i in range(-4, 5)], paint, n)


def bar(c, size, paint, u=X, w=Y):
    a, b, d = (s*.5 for s in size)
    normal = u.cross(w)
    cut = min(a, b, d)*.22
    outline = [(-a+cut,-b),(a-cut,-b),(a,-b+cut),(a,b-cut),
               (a-cut,b),(-a+cut,b),(-a,b-cut),(-a,-b+cut)]
    sweep([[c+u*x+w*y+normal*z for x,y in outline] for z in (-d,d)], paint)


def strut(a, b, width, depth, paint, normal=Z):
    u = (b-a).normalized()
    bar((a+b)*.5, ((b-a).length, width, depth), paint, u, normal.cross(u).normalized())


def grid(rows, paint, wrap=False):
    """Open surface through equal-length rows. paint may be a function of the cell."""
    n = len(rows[0])
    offset = len(vertices)
    vertices.extend(p for row in rows for p in row)
    for j in range(len(rows)-1):
        for i in range(n if wrap else n-1):
            h = (i+1) % n
            faces.append(tuple(offset+k for k in (j*n+i, j*n+h, (j+1)*n+h, (j+1)*n+i)))
            finishes.append(paint(j, i) if callable(paint) else paint)


def tube(points, radius, paint, n=8):
    """A smooth pipe through a path. radius may be a function of path progress."""
    rows, side = [], None
    last = len(points)-1
    for i, p in enumerate(points):
        ahead = (points[min(i+1, last)]-points[max(i-1, 0)]).normalized()
        side = ahead.orthogonal() if side is None else side-ahead*side.dot(ahead)
        side.normalize()
        other = ahead.cross(side)
        r = radius(i/last) if callable(radius) else radius
        rows.append([p+(side*cos(tau*k/n)+other*sin(tau*k/n))*r for k in range(n)])
    sweep(rows, paint)


def ball(c, r, paint, n=10, squash=1):
    # Blossoms and other small beads need only half as many rings.
    half = 2 if n <= 8 else 4
    turn(c, Y, [(r*squash*sin(i*pi/(half*2)), max(.002, r*cos(i*pi/(half*2))))
                for i in range(-half, half+1)], paint, n)


def bez(a, b, c, d, t):
    u = 1-t
    return a*u*u*u+b*3*u*u*t+c*3*u*t*t+d*t*t*t


def curve(a, b, c, d, count):
    return [bez(a, b, c, d, i/count) for i in range(count+1)]


def rough(p, scale=1.0):
    return noise.noise(p*scale)


def chance(i, k=0.0):
    """Stable pseudo-random value in [0, 1) without a global generator."""
    x = sin(i*127.1+k*311.7)*43758.5453
    return x-int(x) if x >= 0 else x-int(x)+1


def boulder(c, rx, rz, y0, y1, paint, rim=None, rings=9, sides=20, taper=.82, wobble=.22):
    """A weathered rock column with a flat crown."""
    rows = []
    for j in range(rings+1):
        t = j/rings
        y = y0+(y1-y0)*t
        k = 1-(1-taper)*t
        row = []
        for i in range(sides):
            a = tau*i/sides
            p = v(c.x+cos(a)*rx*k, y, c.z+sin(a)*rz*k)
            bump = 1+wobble*rough(p, .9)+wobble*.5*rough(p, 2.6)
            row.append(v(c.x+(p.x-c.x)*bump, y, c.z+(p.z-c.z)*bump))
        rows.append(row)
    grid(rows, lambda j, i: rim if rim and j % 4 == 3 else paint, True)
    add(rows[-1], [tuple(range(sides))], rim or paint)
    add(rows[0], [tuple(reversed(range(sides)))], paint)
    return rows


def star(c, r, count=12, sun=True):
    # Paired gold and light facets fold up from the face of the dial.
    for i in range(count):
        ray = radial(i*tau/count)
        flank = Z.cross(ray)*r*(.082 if sun else .096)
        mid = c+ray*r*(.34 if sun else .22)
        tip = c+ray*r*(1 if i%2 == 0 else .69)
        ridge = mid+Z*r*.13
        for side in (-1, 1):
            pts = [c, mid-flank*side, tip, ridge]
            if side < 0:
                pts.reverse()
            add(pts, [(0,1,3), (1,2,3)] if side > 0 else [(0,1,2),(0,2,3)],
                light if side > 0 else gold)
    sphere(c, r*(.30 if sun else .16), gold, Z, .65)
    ring(c+Z*r*.08, r*(.29 if sun else .15), r*.032, light)


def gear(c, r, teeth, axis=Z, phase=0):
    # Alternating root and crest arcs form a continuous toothed annulus.
    u = X
    w = axis.cross(u)
    outline = []
    for i in range(teeth):
        for t, scale in [(-.5,.86),(-.22,.86),(-.15,1),(.15,1),(.22,.86)]:
            outline.append((radial((i+t)*tau/teeth+phase,u,w), scale))
    sweep([[c+axis*r*z+ray*r*(k or s) for ray,s in outline]
           for z,k in [(-.08,None),(.08,None),(.08,.69),(-.08,.69)]], gold, True)
    ring(c+axis*.078*r,.74*r,.028*r,edge,axis,teeth*2)
    for i in range(6):
        ray = radial(tau*i/6+phase,u,w)
        strut(c, c+ray*.75*r, .09*r, .11*r, gold, axis)
    disk(c, .24*r, .24*r, gold, axis)
    disk(c+axis*.13*r, .13*r, .09*r, ink, axis, 8)
    disk(c+axis*.18*r, .068*r, .04*r, light, axis, 8)


def gauge(c, side):
    disk(c,.366,.26,gold,Z)
    disk(c+Z*.14,.32,.052,cream,Z)
    ring(c+Z*.17,.312,.026,ink)
    for i in range(15):
        ray = radial(-.58+i*.31)
        rod(c+Z*.168+ray*(.20 if i%2 == 0 else .243), c+Z*.168+ray*.279,
            .011, copper if i<3 else ink, 6)
    rod(c+Z*.19-Y*.045,c+Z*.19+radial(1.51+side*.56)*.214,.017,ink)
    disk(c+Z*.198,.045,.049,copper,Z,12)


def press():
    turn(O,Y,[(-1.15,2.68),(.08,2.68),(.158,2.636),(.715,2.636)],ink,48)
    for y,r,h,m in [(.12,2.667,.08,gold),(.58,2.67,.11,copper),(.692,2.67,.066,gold),
                    (.74,2.55,.062,jade)]:
        disk(Y*y,r,h,m,Y,48)
    for j in range(32):
        ray = radial(tau*j/32,X,Z)
        disk(ray*2.635+Y*.35,.071,.074,gold,ray,8)
    bed = Z*.22
    for y,r,h,m in [(.91,1.34,.3,copper),(1.16,1.24,.26,ink),(1.32,1.19,.1,gold),
                    (1.45,1.03,.19,steel),(1.56,.96,.055,fire),(1.607,.85,.05,light)]:
        disk(bed+Y*y,r,h,m,Y,40)
    for side in (-1,1):
        toe = v(1.584*side,0,.84)
        disk(toe+Y*3.51,.419,5.55,jade)
        for i in range(14):
            rib = toe+radial(tau*i/14,X,Z)*.414
            rod(rib+Y*1.35,rib+Y*4.76,.035,gold if i%7==0 else jade)
        for y,r,h,m in [(1,.55,.46,copper),(1.29,.52,.14,gold),(1.44,.47,.061,edge),
                        (4.63,.51,.16,gold),(4.87,.57,.31,copper),(5.04,.59,.07,edge),
                        (5.54,.421,1.01,gold),(6.05,.49,.16,ink),(6.23,.46,.22,gold)]:
            disk(toe+Y*y,r,h,m)
        for j in range(9):
            ray = radial(tau*j/9,X,Z)
            disk(toe+Y*4.87+ray*.566,.055,.064,edge,ray,8)
        rear = v(1.54*side,0,-1.22)
        disk(rear+Y*3.48,.31,5.51,copper)
        for y in (1.25,3.44,5.48,6.03):
            disk(rear+Y*y,.365,.145,gold)
        # Twin polished hydraulic sleeves descend independently of the crosshead.
        ram = v(side*.672,0,.18)
        disk(ram+Y*4.99,.284,1.92,gold)
        disk(ram+Y*4.08,.317,.179,copper)
        gauge(toe+Y*4.06+Z*.465, side)
        for j in range(6):
            disk(toe+Y*(1.62+j*.38)+Z*.426,.044,.069,gold,Z,8)
        for x,paint,radius in [(.66,ink,.136),(.66,fire,.096)]:
            a,b = v(side*x,1.34,1.0),v(side*x,.816,2.217)
            lift = Y*(.102 if paint==fire else 0)
            strut(a+lift,b+lift,.155 if paint==ink else .054,radius*2,paint,X)
            if paint==ink:
                for s in (-1,1):
                    rod(a+X*s*.132+Y*.075,b+X*s*.132+Y*.075,.042,gold)
    bar(v(0,5.61,-.12),(3.69,1.24,2.12),copper)
    for y in (5.03,6.21):
        bar(v(0,y,-.12),(3.94,.155,2.27),gold)
    for side in (-1,1):
        center = v(0,6.34,side*1.22)
        disk(center,1.442,.37,gold,Z,60)
        disk(center+Z*side*.2,1.308,.079,copper,Z,60)
        ring(center+Z*side*.25,1.273,.045,light)
        for i in range(24):
            disk(center+Z*side*.19+radial(i*tau/24)*1.371,.033,.046,edge,Z,8)
        if side == 1:
            star(center+Z*.253,1.204,16)
        else:
            gear(center-Z*.32,1.14,24,-Z)
    # Radiant coin crown: the silhouette that reads from the arrival landing.
    for face in (-1, 1):
        hub = v(0, 6.34, face*1.22)
        for i in range(24):
            ray = radial(i*tau/24)
            if ray.y < -.12:
                continue
            tip = 2.12 if i % 2 == 0 else 1.78
            strut(hub+ray*1.40, hub+ray*tip, .15 if i % 2 == 0 else .10, .11, gold, Z)
            strut(hub+ray*1.46+Z*face*.065, hub+ray*(tip-.16)+Z*face*.065, .045, .02, light, Z)
            if i % 2 == 0:
                ball(hub+ray*(tip+.09), .10, edge, 8)
        ring(hub+Z*face*.30, 1.02, .034, molten)
    # Arched furnace windows either side of the crown glow on the crosshead.
    for side in (-1, 1):
        w = v(side*1.46, 5.55, .955)
        bar(w, (.62, .66, .045), gold)
        bar(w+Z*.03, (.48, .52, .04), glow_low)
        for dx in (-.12, .12):
            bar(w+X*dx+Z*.055, (.03, .52, .02), ink)
        bar(w+Z*.056, (.48, .03, .02), ink)
    # Molten runner from the die, fresh coins and hot vents around the bed.
    ring(bed+Y*1.075, 1.27, .045, molten, Y, 56)
    bar(bed+v(0, 1.075, 1.62), (.30, .06, .74), molten)
    for s in (-1, 1):
        bar(bed+v(s*.19, 1.10, 1.62), (.07, .10, .80), gold)
    for stack, count in ((-.78, 4), (.78, 6)):
        for j in range(count):
            disk(bed+v(stack, 1.10+j*.052, 1.03), .17, .046, edge if j % 2 else gold, Y, 18)
    for j in range(40):
        a = tau*j/40
        ray = radial(a, X, Z)
        rod(ray*2.662+Y*.20, ray*2.662+Y*.50, .032, molten, 6)
    commit("SunPress")
    for y,r,h,m in [(.078,.864,.156,fire),(.162,.972,.09,edge),(.364,1.042,.327,gold),
                    (.61,.983,.161,ink),(.825,.91,.27,copper)]:
        disk(bed+Y*y,r,h,m,Y,36)
    for i in range(16):
        ray = radial(i*tau/16,X,Z)
        disk(bed+ray*1.038+Y*.36,.048,.066,ink,ray,8)
    for s in (-1,1):
        disk(v(.672*s,2.054,.18),.214,2.478,steel)
    commit("StampAndPiston").location = point(Y*3.02)
    export("foundry_sun_press")


def gantry():
    for side in (-1,1):
        x = 3.68*side
        for face in (-1,1):
            a = v(3.86*side,.34,face*1.08)
            b = v(x,5.22,face*.337)
            bar(a,(.86,.424,.735),ink)
            bar(a+Y*.23,(.83,.126,.689),yellow)
            strut(a,b,.34,.46,ink,X)
            strut(a+X*.224*side,b+X*.224*side,.212,.034,yellow,X)
            for j in range(8):
                p = a.lerp(b,.09+.108*j)
                disk(p+Z*.158*face,.053,.071,gold,Z,8)
            for j in range(3):
                p = a.lerp(b,.10+.279*j)
                q = a.lerp(b,.379+.279*j)
                strut(p,v(q.x,q.y,-q.z),.154,.175,steel,X)
            bar(b,(.88,1.12,.288),yellow)
            for dx in (-.29,.29):
                for dy in (-.326,.326):
                    disk(b+v(dx,dy,.151*face),.07,.085,ink,Z,8)
        for y in (4.73,5.52):
            bar(v(0,y,.345*side),(8.53,.177,.212),yellow)
            bar(v(0,y+.101,.345*side),(8.54,.037,.246),gold)
        for j in range(16):
            a = v(-3.52+j*.44,4.779+(j%2)*.69,.334*side)
            b = v(a.x+.44,10.248-a.y,a.z)
            strut(a,b,.135,.139,yellow)
            disk(a+Z*.079*side,.045,.041,ink,Z,8)
        bar(v(0,5.107,.261*side),(7.01,.553,.052),ink)
        for x in (-2.87,2.87):
            disk(v(x,4.64,side*.324),.171,.148,ink)
            disk(v(x,4.545,side*.324),.138,.067,light)
    for x in (-2.15, -.75, .75, 2.15):
        for face in (-1, 1):
            lamp_at = v(x, 4.43, .40*face)
            rod(lamp_at+Y*.34, lamp_at+Y*.08, .022, ink, 6)
            disk(lamp_at+Y*.10, .11, .05, gold, Y, 12)
            ball(lamp_at, .09, light, 10)
    for side in (-1, 1):
        crest = v(3.68*side, 5.86, 0)
        disk(crest, .30, .34, gold, Y, 20)
        ball(crest+Y*.34, .21, glow_low, 14)
        ring(crest+Y*.34, .25, .02, gold, Z, 24)
    commit("RivetedGantry")
    for face in (-1,1):
        bar(v(0,5.078,.595*face),(1.744,.938,.202),ink)
        bar(v(0,5.11,.711*face),(1.291,.51,.066),yellow)
        lean = (X+Y).normalized()
        cross = (Y-X).normalized()
        for x in (-.38, 0, .38):
            gem = v(x, 5.11, .752*face)
            bar(gem, (.25, .25, .05), ink, lean, cross)
            bar(gem+Z*.035*face, (.18, .18, .05), gold, lean, cross)
            bar(gem+Z*.067*face, (.11, .11, .04), aqua, lean, cross)
        for x in (-.613,.613):
            c = v(x,5.806,.387*face)
            disk(c,.225,.257,ink,Z)
            disk(c+Z*.129*face,.154,.109,steel,Z)
            disk(c+Z*.186*face,.073,.062,gold,Z,8)
            strut(c+Z*.24*face,c+Z*.24*face-Y*.461,.134,.079,yellow)
    disk(v(0,5.757,0),.29,1.172,steel,X)
    for j in range(-6,7):
        ring(v(.079*j,5.757,0),.292,.033,ink,X,20)
    bar(v(0,4.683,0),(1.412,.26,1.08),yellow)
    commit("CraneTrolley").location = point(X*-1.51)
    for x in (-.42,.42):
        for z in (-.28,.28):
            rod(v(x,0,z),v(x,1,z),.032,ink)
            rod(v(x+.023,0,z+.015),v(x+.023,1,z+.015),.011,steel,6)
    cables = commit("Suspension")
    cables.location = point(v(-1.51,2.134,0))
    cables.scale.z = 2.486
    for y,r,h,m in [(.084,.907,.151,copper),(.157,1.175,.115,gold),(.336,1.125,.262,ink),
                    (.492,1.16,.077,aqua),(.594,1.191,.126,gold),(.697,.986,.081,steel),
                    (.858,.724,.264,jade),(1.017,.617,.144,yellow)]:
        disk(Y*y,r,h,m,Y,40)
    for j in range(20):
        ray = radial(j*tau/20,X,Z)
        disk(ray*1.125+Y*.327,.063,.041,gold,ray,8)
        strut(ray*.721+Y*.913,ray*1.072+Y*.636,.068,.102,gold,Y.cross(ray))
    for r in (.54,.75,.884):
        ring(Y*.01,r,.026,fire,Y,32)
    commit("Electromagnet").location = point(v(-1.51,1.06,0))
    export("foundry_gantry")


def orrery():
    for y,r,h,m in [(.077,1.06,.15,gold),(.18,.964,.107,ink),(.357,.86,.245,jade),
                    (.52,.757,.084,gold),(.808,.432,.518,ink),(1.075,.628,.095,gold)]:
        disk(Y*y,r,h,m,Y,44)
    for i in range(16):
        a = radial(tau*i/16,X,Z)
        rod(a*.652+Y*.526,a*.415+Y*.976,.041,gold)
        disk(a*.861+Y*.359,.055,.029,edge,a,8)
    gear(Y*.346,1.052,32,Y)
    hub = Y*2.442
    rod(Y*1.04,hub,.079,gold)
    for s in (-1,1):
        p = v(s*1.643,2.442,0)
        strut(v(s*.75,.46,0),p,.135,.146,gold)
        disk(p,.141,.247,ink,Z)
        disk(p+Z*.142,.092,.079,gold,Z)
    for r,w,m in [(1.756,.047,gold),(1.619,.034,edge),(1.54,.021,gold),(.652,.016,edge)]:
        ring(hub,r,w,m,Z,72)
    for i in range(72):
        ray = radial(i*tau/72)
        rod(hub+ray*(1.544 if i%3==0 else 1.632), hub+ray*1.748,
            .022 if i%3==0 else .011,gold,6)
        if i%6 == 0:
            sphere(hub+ray*1.686+Z*.036,.058,light,n=10)
    for axis in (v(.87,.38,.29),v(-.53,.80,.45)):
        ring(hub,1.493,.031,gold,axis,64)
    sphere(hub,.464,light,n=36)
    for j in range(-2,3):
        ring(hub+Y*.133*j,(.465**2-(.133*j)**2)**.5,.014,gold,Y)
    for j in range(24):
        a = radial(j*tau/24)
        rod(hub+a*.474,hub+a*(.588 if j%2 else .694),.018,edge,6)
    commit("CelestialAstrolabe")
    for i,(r,angle,size,m) in enumerate([(1.031,2.89,.191,ruby),(1.372,.35,.24,blue),(.815,1.26,.125,jade)]):
        tilt = [.31,-.37,-.76][i]
        u = radial(tilt)
        pole = Z.cross(u)
        ring(hub,r,.021,gold,pole,56)
        p = hub+radial(angle,u,Z)*r
        sphere(p,size,m,pole,n=24)
        ring(p,size,.015,edge,pole,28)
        ring(p,size*1.43,.023,gold,pole,32)
        if i!=2:
            ring(p,size*1.69,.012,aqua if i==1 else light,pole,32)
    commit("LibraryOrrery",hub)
    export("orbital_orrery")


def shuttle():
    """Retro-futurist racer, nose toward -Z, resting on two skids at y=0."""
    spine = .74
    stations = [(-2.10,.012,.012,-.05),(-1.93,.09,.075,-.04),(-1.66,.20,.16,-.03),
                (-1.25,.31,.25,-.01),(-.72,.41,.33,0),(-.12,.46,.37,0),(.42,.44,.35,0),
                (.84,.38,.30,.01),(1.14,.29,.23,.02),(1.30,.19,.15,.02)]
    sides = 32
    rows = [[v(rx*cos(tau*i/sides), spine+lift+ry*sin(tau*i/sides), z) for i in range(sides)]
            for z, rx, ry, lift in stations]
    for j in range(len(rows)-1):
        for i in range(sides):
            h = (i+1) % sides
            upper = sin(tau*(i+.5)/sides) > -.08
            paint = ink if j < 1 else (cream if upper else coral)
            add([rows[j][i], rows[j][h], rows[j+1][h], rows[j+1][i]], [(0,1,2,3)], paint)
    add(rows[-1], [tuple(range(sides))], ink)
    for i in (1, 15):
        tube([row[i] for row in rows[1:]], .022, coral if i == 1 else coral, 6)
    ring(v(0, spine-.028, -1.62), .197, .018, gold, Z, 40)
    ring(v(0, spine+.002, .78), .372, .024, gold, Z, 48)
    # Teardrop canopy with a brass sill and a single spine frame.
    glass = [(-1.30,.02,.0),(-1.10,.19,.11),(-.78,.28,.23),(-.40,.31,.29),
             (-.05,.28,.26),(.26,.20,.16),(.50,.05,.04)]
    bubble = [[v(w*cos(pi*i/16), spine+.25+h*sin(pi*i/16)+.04, z) for i in range(17)]
              for z, w, h in glass]
    grid(bubble, blue)
    for i in (0, 16):
        tube([row[i] for row in bubble], .030, gold, 8)
    tube([row[8] for row in bubble], .016, edge, 6)
    tube(bubble[3], .022, gold, 8)
    for s in (-1, 1):
        # Swept delta foil with a lifted tip and a lit leading edge.
        front = curve(v(.34*s,.70,-.62), v(.80*s,.70,-.14), v(1.30*s,.68,.34), v(1.74*s,.72,.70), 10)
        back = curve(v(.34*s,.70,.98), v(.82*s,.70,.82), v(1.28*s,.68,.86), v(1.72*s,.72,1.10), 10)
        for lift, paint in ((.045, cream), (-.035, coral)):
            sheet = [[a.lerp(b, k/6)+Y*lift*sin(pi*(.12+.76*k/6)) for k in range(7)]
                     for a, b in zip(front, back)]
            grid(sheet, paint)
        band = [[a.lerp(b, f)+Y*.052 for f in (.56, .76)] for a, b in zip(front, back)]
        grid(band[1:-1], coral)
        tube(front, .034, gold, 8)
        tube(back, .024, ink, 6)
        tip = [v(1.73*s,.72,.70), v(1.79*s,1.12,1.02), v(1.80*s,1.13,1.20), v(1.72*s,.72,1.10)]
        add(tip, [(0,1,2,3)], coral)
        for a, b in zip(tip, tip[1:]+tip[:1]):
            rod(a, b, .022, gold, 6)
        ball((tip[1]+tip[2])*.5, .055, aqua, 10)
        # Fat warm engines slung under the wing roots.
        nozzle = v(.60*s, .60, 0)
        turn(nozzle, Z, [(-.50,.03),(-.46,.17),(-.30,.235),(.45,.275),(.86,.255),(1.08,.215)], cream, 28)
        for z, r, h, m in [(-.36,.232,.09,gold),(.20,.282,.20,coral),(.66,.286,.08,gold),
                           (.96,.252,.10,ink),(1.12,.262,.09,gold)]:
            disk(nozzle+Z*z, r, h, m, Z, 28)
        ball(nozzle+Z*-.48, .085, aqua, 12)
        ring(nozzle+Z*1.175, .205, .036, aqua, Z, 36)
        disk(nozzle+Z*1.17, .175, .03, thruster, Z, 24)
        turn(nozzle, Z, [(1.18,.13),(1.34,.085),(1.52,.008)], thruster, 16)
        strut(v(.34*s,.66,.30), v(.52*s,.62,.30), .20, .34, gold)
        foot = v(.55*s, .045, .10)
        tube([foot+v(0,.09,-.82), foot+v(0,0,-.66), foot+v(0,0,.62), foot+v(0,.05,.76)], .045, steel, 8)
        for z in (-.40, .42):
            rod(foot+Z*z, v(.36*s,.55,z*.8), .034, gold, 8)
    # One swept tail fin, inset in cream.
    fin = [v(0,1.02,.34), v(0,1.82,1.20), v(0,1.82,1.44), v(0,.96,1.20)]
    heart = sum(fin, O.copy())*.25
    sweep([[p+X*d for p in fin] for d in (-.038, .038)], coral)
    for side in (-1, 1):
        add([heart+(p-heart)*.58+X*side*.043 for p in fin], [(0,1,2,3)], cream)
    tube([fin[0], fin[1], fin[2], fin[3]], .026, gold, 8)
    ball(fin[2], .05, aqua, 10)
    commit("MeridianShuttle")
    export("orbital_shuttle")


def pavilion():
    # The host's door occupies the chord at z=3.85. All clockwork below
    # the lintel is recessed behind the casing, including the raised star.
    for s in (-1,1):
        toe = v(s*2.034,0,4.045)
        disk(toe+Y*2.038,.174,4.076,ink)
        for j in range(10):
            p = toe+radial(tau*j/10,X,Z)*.175
            rod(p+Y*.62,p+Y*3.59,.022,gold)
        for h,r,d,m in [(.174,.28,.347,gold),(.424,.245,.157,ink),(.58,.252,.108,gold),
                        (.675,.217,.053,edge),(3.59,.222,.09,edge),(3.72,.253,.156,gold),
                        (3.882,.291,.121,ink),(4.013,.308,.143,gold),(4.133,.206,.1,light)]:
            disk(toe+Y*h,r,d,m)
        for base in (toe+Y*4.14,v(s*3.484,3.04,2.356)):
            disk(base+Y*.163,.102,.339,gold)
            disk(base+Y*.31,.222,.11,edge)
            sphere(base+Y*.586,.207,light,Y,1.33)
            for j in range(6):
                ray = radial(j*tau/6,X,Z)
                rod(base+Y*.342+ray*.194,base+Y*.809+ray*.194,.016,gold,6)
            turn(base,Y,[(.804,.24),(.871,.222),(.974,.094),(1.083,.034)],gold,12)
            sphere(base+Y*1.082,.056,edge,n=10)
        strut(v(s*2.05,3.826,4.023),v(s*3.534,2.967,2.311),.142,.168,gold)
    for z,r,h,wire,paint in [(3.97,2.03,1.43,.118,gold),(3.967,1.866,1.248,.048,light),
                             (3.83,2.284,1.69,.097,ink),(3.903,2.298,1.711,.036,edge),
                             (2.348,3.663,2.854,.154,gold),(2.457,3.454,2.638,.046,light)]:
        for i in range(32):
            def arch(a):
                return v(r*cos(a), (3.987 if r<3 else 2.24)+h*sin(a), z)
            a,b = arch(pi*i/32),arch(pi*(i+1)/32)
            strut(a,b,wire*1.93,wire*1.77,paint)
            if r==2.03:
                rod(a, a+radial(pi*i/32)*.31-Z*.117, .041,gold)
                sphere(a+Z*.119,.044,light,n=8)
    bar(v(0,4.035,3.92),(4.041,.187,.47),ink)
    bar(v(0,4.11,4.149),(4.11,.071,.079),edge)
    dial = v(0,5.18,4.067)
    disk(dial,1.137,.411,gold,Z,64)
    disk(dial+Z*.221,1.023,.112,ink,Z,64)
    for r,m in [(.995,edge),(.847,gold),(.471,gold)]:
        ring(dial+Z*.29,r,.021,m)
    for i in range(48):
        ray = radial(i*tau/48)
        rod(dial+Z*.289+ray*.858,dial+Z*.289+ray*.964,.017,light if i%4==0 else gold,6)
    star(dial+Z*.303,.841,8,False)
    for s in (-1,1):
        gear(v(1.452*s,4.506,4.017),.49,16,Z,.11*s)
    # A recessed watch movement fills the view when the live door is hidden.
    disk(v(0,1.965,2.992),1.858,.184,ink,Z,64)
    for r,m in [(1.791,gold),(1.644,edge),(1.563,gold)]:
        ring(v(0,1.965,3.092),r,.035,m,Z,64)
    for j in range(48):
        ray = radial(tau*j/48)
        p = v(0,1.965,3.105)
        rod(p+ray*1.637,p+ray*1.768,.018,light if j%4==0 else gold,6)
    # A live furnace burns behind the movement, so every wheel reads as a
    # black-and-gold silhouette against hot amber.
    hearth = v(0, 1.965, 3.090)
    disk(hearth, 1.50, .012, ember_deep, Z, 64)
    for i in range(36):
        ray = radial(tau*i/36)
        flank = Z.cross(ray)
        reach = 1.47 if i % 3 == 0 else (1.18 if i % 3 == 1 else .92)
        base = hearth+Z*.010+ray*.30
        add([base-flank*.12, hearth+Z*.010+ray*reach+flank*.035*sin(i), base+flank*.12],
            [(0, 1, 2)], molten if i % 2 else fire)
    disk(hearth+Z*.016, .60, .006, fire, Z, 48)
    disk(hearth+Z*.021, .34, .006, pour, Z, 40)
    disk(hearth+Z*.026, .17, .006, ember_core, Z, 32)
    for r in (.60, 1.02):
        ring(hearth+Z*.028, r, .014, pour, Z, 56)
    gear(v(-.478,1.768,3.126),.96,28)
    gear(v(.824,2.506,3.126),.66,20,Z,.14)
    gear(v(.76,1.333,3.126),.456,14,Z,.23)
    gear(v(-.322,3.001,3.126),.381,12,Z,.25)
    for s in (-1,1):
        for y in (.61,3.297):
            star(v(s*1.431,y,3.086),.216,8,False)
    commit("MeridianPavilion")

    # Tapered hexagonal lances have a second internal shoulder and a
    # narrow luminous bevel on each edge, also visible from the return.
    edges = []
    for i in range(-2,3):
        up = v(sin(.37*i),cos(.37*i),-.07*abs(i)).normalized()
        across = v(up.y,-up.x,0).normalized()
        depth = across.cross(up)
        root = Y*3.343
        h = 8.29-.66*abs(i)
        r = .94-.057*abs(i)
        rows = [[root+up*height+radial(tau*j/6,across,depth)*r*width for j in range(6)]
                for height,width in [(.38,.16),(h*.48,.659),(h-1.62,1),(h,.012)]]
        for k,paint in enumerate((aqua,blue,aqua if i==0 else blue)):
            sweep(rows[k:k+2],paint,caps=False)
            for j in range(6):
                edges.append((rows[k][j],rows[k+1][j]))
                if k==2:
                    edges.append((rows[k][j],rows[k][(j+1)%6]))
        add(rows[-1],[tuple(range(6))],aqua)
        add(rows[0],[tuple(reversed(range(6)))],blue)
    commit("FiveIceLances")
    for a,b in edges:
        rod(a,b,.013,aqua,5)
    commit("CrystalBevels")
    export("aurora_pavilion")


# ---------------------------------------------------------------- Ember Foundry
# Unless noted, the models below are sculpted in hall coordinates and
# instanced at the origin, so their anchoring can be read straight off.
def vault():
    """Columnar basalt ribs that spring from the lava channel and the eaves."""
    eave, half, rise = 6.432, 12.63, 5.588

    def on_arc(t, z):
        return v((half+.62)*cos(t), eave+(rise+.62)*sin(t), z)

    def outward(t):
        return v(cos(t)/(half+.62), sin(t)/(rise+.62), 0).normalized()

    for index, z in enumerate((-8.17, -4.0, 0.0, 4.75)):
        count, sides = 54, 14
        rows = []
        for j in range(count+1):
            f = j/count
            t = f*pi*.5
            p, n = on_arc(t, z), outward(t)
            thick, deep = .84-.40*f, .74-.30*f
            row = []
            for i in range(sides):
                a = tau*i/sides
                spoke = n*cos(a)*thick+Z*sin(a)*deep
                bump = 1+.20*rough(p+spoke, 1.2)+.11*rough(p+spoke, 3.3)+(.09 if (j//3+i) % 2 else -.05)
                row.append(p+spoke*bump)
            rows.append(row)
        grid(rows, lambda j, i: basalt_warm if (j//3+i+index) % 9 == 0 else basalt, True)
        add(rows[0], [tuple(reversed(range(sides)))], basalt)
        add(rows[-1], [tuple(range(sides))], basalt)
        # Molten fissures follow the rock itself, on the face that meets the eye.
        crack = [rows[j][3 if (j//4) % 2 else 4]+Z*.045 for j in range(3+index, count-9)]
        tube(crack, lambda f: .048*(1-f*.6), molten, 6)
        low = [on_arc(j/count*pi*.5, z)-outward(j/count*pi*.5)*(1.02*(.84-.40*j/count))
               + Z*.15*sin(j*.8+index*2) for j in range(2, count-5)]
        tube(low, lambda f: .058*(1-f*.5), molten, 6)
        for j in range(7+index*2, count-6, 11):
            f = j/count
            t = f*pi*.5
            root = on_arc(t, z)-outward(t)*(.84-.40*f)*.82
            length = .55+.75*chance(j, index)
            turn(root, -Y, [(-.24, .30), (length*.38, .15), (length, .006)], basalt, 9)
    # A keystone ridge ties the four crowns together.
    crown = eave+rise+.62
    spine = [v(.10*sin(k*.9), crown+.06*sin(k*1.7), -8.5+k*.45) for k in range(31)]
    tube(spine, lambda f: .40+.10*sin(f*37), basalt, 11)
    tube([p-Y*.45 for p in spine], .036, molten, 6)
    # Buttresses stand outboard of the balustrade and drop into the channel.
    for z, deep in ((-4.0, .92), (0.0, .66)):
        boulder(v(13.72, 0, z), .94, deep, -2.55, 6.72, basalt, basalt_warm, 13, 18, .84, .18)
        boulder(v(14.55, 0, z), .9, deep*.9, -2.6, 1.2, basalt, basalt_warm, 5, 12, .74, .2)
        run = [v(12.68+.09*sin(k*1.9), 5.9-k*.78, z+.2*sin(k*1.3)) for k in range(11)]
        tube(run, .07, molten, 7)
        pool = [v(13.9+1.7*cos(tau*k/28), -1.73, z+deep*1.5*sin(tau*k/28)) for k in range(29)]
        tube(pool, .10, molten, 6)
    for z in (-8.17, 4.75):
        turn(v(13.2, 6.62, z), -Y, [(-.36, .42), (-.08, .76), (.62, .50), (1.35, .22), (1.95, .006)], basalt, 11)
        ring(v(13.2, 6.45, z), .70, .05, molten, Y, 24)
    commit("CavernRibs", crease=.55)
    export("foundry_vault")


def overhead_crane():
    """Riveted travelling bridge that frames the arrival view. Its magnet hangs at 5.7 m."""
    z = -7.0
    for face in (-.34, .34):
        for y in (7.98, 8.62):
            bar(v(0, y, z+face), (22.5, .17, .17), yellow)
            bar(v(0, y+.098, z+face), (22.52, .035, .20), gold)
        for j in range(30):
            step = 22.4/30
            x = -11.2+j*step
            a, b = v(x, 7.98 if j % 2 else 8.62, z+face), v(x+step, 8.62 if j % 2 else 7.98, z+face)
            strut(a, b, .10, .09, yellow)
            disk(a+Z*.09*(1 if face > 0 else -1), .052, .05, ink, Z, 8)
        for j in range(61):
            disk(v(-11.1+j*.37, 7.98, z+face+(.095 if face > 0 else -.095)), .027, .03, edge, Z, 6)
    for x in [-11.2+j*2.8 for j in range(9)]:
        strut(v(x, 7.98, z-.34), v(x, 7.98, z+.34), .11, .11, ink, Y)
        strut(v(x, 8.62, z-.34), v(x, 8.62, z+.34), .11, .11, yellow, Y)
    for side in (-1, 1):
        foot = v(12.55*side, 6.45, z)
        for y in (7.98, 8.62):
            strut(foot, v(11.2*side, y, z), .24, .52, yellow)
        bar(foot, (.62, .34, .92), ink)
        bar(v(11.0*side, 8.30, z), (.56, 1.02, .90), yellow)
        for k in range(-2, 3):
            strut(v(11.0*side+.09*k*2.4-.10, 7.92, z+.47), v(11.0*side+.09*k*2.4+.10, 8.66, z+.47), .075, .03, ink)
        ball(v(11.0*side, 9.02, z), .15, glow_low, 12)
        ring(v(11.0*side, 9.02, z), .19, .022, gold, Z, 24)
    plate = v(0, 8.30, z+.47)
    bar(plate, (2.35, .98, .14), ink)
    bar(plate+Z*.08, (2.20, .84, .06), gold)
    bar(plate+Z*.12, (2.04, .70, .05), jade)
    # The board counts the seals. Each lit gem is a part of its own.
    lean, cross = (X+Y).normalized(), (Y-X).normalized()
    gems = [plate+v(x, 0, .17) for x in (-.62, 0, .62)]
    for gem in gems:
        bar(gem, (.36, .36, .07), gold, lean, cross)
        bar(gem+Z*.045, (.24, .24, .04), ink, lean, cross)
    # Trolley, wound drum, falls and magnet that carries the hall's sun (foundry_pour.py).
    x = -3.3
    bar(v(x, 8.88, z), (1.85, .34, 1.05), ink)
    bar(v(x, 9.08, z), (1.6, .08, .9), gold)
    disk(v(x, 9.40, z), .33, 1.25, steel, X, 24)
    for k in range(-7, 8):
        ring(v(x+k*.075, 9.40, z), .335, .033, ink, X, 22)
    for side in (-1, 1):
        disk(v(x+side*.70, 9.40, z), .44, .11, yellow, X, 24)
        for dz in (-.36, .36):
            disk(v(x+side*.72, 8.78, z+dz), .16, .12, gold, X, 16)
    bar(v(x, 7.55, z), (1.25, .30, .80), yellow)
    for dx in (-.42, .42):
        for dz in (-.24, .24):
            rod(v(x+dx, 7.45, z+dz), v(x+dx*1.25, 6.45, z+dz), .030, ink, 7)
        rod(v(x+dx, 8.72, z), v(x+dx, 7.68, z), .030, ink, 7)
    for y, r, h, m in [(6.40, .52, .14, copper), (6.25, .92, .20, gold), (6.07, 1.05, .17, ink),
                       (5.95, 1.07, .07, aqua), (5.86, 1.02, .12, gold), (5.77, .80, .06, steel)]:
        disk(v(x, y, z), r, h, m, Y, 44)
    for lx in (-8.6, -1.4, 3.4, 9.0):
        rod(v(lx, 7.90, z), v(lx, 7.32, z), .020, ink, 6)
        disk(v(lx, 7.33, z), .17, .08, gold, Y, 16)
        ball(v(lx, 7.14, z), .17, light, 12)
    commit("OverheadCrane")
    for k, gem in enumerate(gems):
        bar(gem+Z*.07, (.23, .23, .05), aqua, lean, cross)
        commit("Gem%d" % k)
    export("foundry_overhead_crane")


def casting_table():
    """A gold-pouring forge on its own basalt stack. Local +Z faces the guest."""
    boulder(v(0, 0, -.1), 3.55, 2.25, -2.5, 1.45, basalt, basalt_warm, 10, 34, .94, .14)
    for k, x in enumerate((-2.5, -.85, 1.2, 2.7)):
        # Lava wells over the lip and runs down in one slow, narrowing tongue.
        run = [v(x+.11*sin(j*.34+k*2.1)+.04*sin(j*.9+k), 1.38-j*(.13+.012*k), 2.36-.035*x*x+.012*j)
               for j in range(22+3*(k % 2))]
        tube(run, lambda f: .085*(1-f)**.6+.016, molten, 8)
        ball(run[0], .15, molten, 10, .7)
        ball(run[-1], .045, pour, 8)
    bar(v(0, 1.55, 0), (6.9, .22, 4.1), copper)
    bar(v(0, 1.68, 0), (6.98, .07, 4.18), gold)
    bar(v(0, 2.18, .28), (5.25, .96, 2.35), jade)
    for y in (1.76, 2.62):
        bar(v(0, y, .28), (5.36, .10, 2.45), gold)
    lean, cross = (X+Y).normalized(), (Y-X).normalized()
    for x in (-.78, 0, .78):
        gem = v(x, 2.18, 1.49)
        bar(gem, (.40, .40, .07), gold, lean, cross)
        bar(gem+Z*.05, (.27, .27, .05), aqua, lean, cross)
    for x in (-2.35, -1.7, 1.7, 2.35):
        rod(v(x, 1.80, 1.50), v(x, 2.56, 1.50), .07, gold, 10)

    slope = v(0, -.74, 2.45).normalized()
    normal = slope.cross(X).normalized()
    if normal.y < 0:
        normal = -normal
    heart = v(0, 3.06, .36)

    def bed_at(x, along, lift=0):
        return heart+X*x+slope*along+normal*lift

    bar(bed_at(0, 0, -.08), (5.05, 2.55, .24), gold, X, slope)
    bar(bed_at(0, 0, .06), (4.82, 2.32, .09), marble, X, slope)
    for x in (-1.0, -.22):
        for along in (-.52, .26):
            bar(bed_at(x, along, .13), (.72, .72, .06), gold, X, slope)
            bar(bed_at(x, along, .165), (.64, .64, .05), marble, X, slope)
    run = [(-1.95, -.86), (-1.62, -.60), (-1.42, -.18), (-.98, -.14), (-.62, -.14),
           (-.60, .22), (-.56, .62), (-.05, .66), (.42, .66), (.76, .34), (1.12, .16)]
    channel = [bed_at(x, along, .21) for x, along in run]
    tube(channel, .088, molten, 10)
    for p in channel[1:-1]:
        ball(p, .092, molten, 8)
    mould = bed_at(1.58, .14, .16)
    disk(mould, .86, .09, gold, normal, 48)
    disk(mould+normal*.055, .70, .04, molten, normal, 44)
    ring(mould+normal*.09, .74, .04, edge, normal, 52)
    for i in range(16):
        ray = radial(tau*i/16, X, slope)
        strut(mould+ray*.26+normal*.10, mould+ray*(.62 if i % 2 == 0 else .47)+normal*.10,
              .085, .04, pour, normal)
    disk(mould+normal*.10, .27, .05, pour, normal, 28)
    stud = bed_at(2.22, -.95, .14)
    disk(stud, .24, .12, gold, normal, 24)
    ball(stud+normal*.10, .12, pour, 10)
    # Tilting crucible on a brass yoke, pouring into the head of the runner.
    pot = v(-2.35, 4.22, -.42)
    axis = v(.66, .72, .20).normalized()
    turn(pot, axis, [(-.50, .02), (-.48, .34), (-.22, .55), (.20, .61), (.44, .54), (.50, .63),
                     (.56, .55), (.46, .47)], copper, 32)
    for h, r in ((-.24, .565), (.22, .625)):
        ring(pot+axis*h, r, .040, gold, axis, 40)
    disk(pot+axis*.45, .49, .03, pour, axis, 32)
    lip = pot+axis*.50+v(.52, -.36, .10)
    stream = curve(lip, lip+v(.42, .02, .07), channel[0]+v(0, .62, 0), channel[0], 16)
    tube(stream, lambda f: .105-.045*f, pour, 10)
    ball(channel[0], .15, pour, 10)
    for z in (-.92, .12):
        strut(v(-2.75, 2.7, z), pot+v(-.20, -.10, z-pot.z), .16, .16, gold)
        disk(pot+v(-.20, -.10, z-pot.z), .14, .14, ink, Z, 16)
    # Brass gauge console, sun crest, red valve and the copper still behind.
    bar(v(.25, 3.92, -1.30), (4.3, 1.62, .50), ink)
    bar(v(.25, 3.92, -1.05), (4.08, 1.42, .08), gold)
    bar(v(.25, 3.92, -.99), (3.90, 1.24, .05), copper)
    for k, x in enumerate((-.55, .55, 1.65)):
        gauge(v(x, 3.96, -.84), k-1)
    wheel = v(2.78, 3.35, -.86)
    ring(wheel, .34, .055, ruby, Z, 32)
    for i in range(5):
        rod(wheel, wheel+radial(tau*i/5)*.33, .030, ruby, 8)
    disk(wheel+Z*.03, .085, .08, edge, Z, 10)
    for s in (-1, 1):
        for k, (x, height, r) in enumerate(((2.72, 5.62, .19), (3.18, 4.55, .13))):
            foot = v(s*x, 1.7, -1.34-k*.3)
            top = v(s*x, height, -1.34-k*.3)
            path = [foot, foot.lerp(top, .5), top]
            path += curve(top, top+v(0, .62, 0), v(s*1.35, height+.62, -1.40), v(s*1.20, height-.1, -1.40), 12)[1:]
            tube(path, r, copper, 14)
            for y in (2.2, 3.4, height-.12):
                disk(v(s*x, y, foot.z), r*1.28, .12, gold, Y, 18)
        stack = v(s*3.12, 0, -1.02)
        rod(stack+Y*1.65, stack+Y*5.5, .15, ink, 14)
        disk(stack+Y*5.5, .25, .18, gold, Y, 18)
        ball(stack+Y*5.66, .17, thruster, 12)
        for k in range(3):
            disk(stack+Y*(2.5+k*1.0), .19, .07, copper, Y, 14)
        lamp_at = v(s*3.16, 0, 1.72)
        rod(lamp_at+Y*1.66, lamp_at+Y*2.82, .055, gold, 10)
        ball(lamp_at+Y*3.02, .22, light, 14)
        ring(lamp_at+Y*3.02, .25, .022, gold, Y, 24)
    crest = v(0, 5.58, -1.30)
    for x in (-.55, .55):
        rod(v(x, 4.7, -1.30), v(x*.5, 5.3, -1.30), .06, gold, 10)
    disk(crest, .86, .20, gold, Z, 56)
    disk(crest+Z*.11, .76, .04, copper, Z, 52)
    ring(crest+Z*.14, .73, .035, molten, Z, 60)
    star(crest+Z*.14, .74, 16)
    commit("CastingForge")
    export("foundry_casting_table")


def murano_window():
    """Backlit storefront for a 2.4 m alcove. Origin on the floor, front +Z."""
    for y0, y1, paint in ((.56, 1.12, glow_low), (1.12, 1.78, glow_mid), (1.78, 2.40, glow_high)):
        add([v(-1.19, y0, .02), v(1.19, y0, .02), v(1.19, y1, .02), v(-1.19, y1, .02)], [(0, 1, 2, 3)], paint)
    for x in (-1.20, 1.20):
        bar(v(x, 1.48, .12), (.09, 1.92, .26), gold)
    for x in (-.40, .40):
        bar(v(x, 1.48, .06), (.035, 1.86, .05), walnut)
    for y in (.56, 2.42):
        bar(v(0, y, .14), (2.50, .09, .30), gold)
    for y in (.93, 1.58):
        bar(v(0, y, .17), (2.36, .055, .30), walnut)
        bar(v(0, y+.012, .325), (2.36, .028, .020), edge)
    colours = [g_aqua, g_rose, g_indigo, g_honey, g_mint]
    shapes = [
        [(0, .07), (.02, .10), (.10, .125), (.19, .09), (.27, .035), (.36, .040), (.39, .070)],
        [(0, .09), (.04, .115), (.14, .10), (.20, .030), (.33, .028), (.36, .048), (.44, .020), (.47, .004)],
        [(0, .045), (.015, .020), (.10, .022), (.13, .085), (.26, .115), (.29, .120)],
        [(0, .06), (.05, .075), (.22, .070), (.29, .028), (.44, .024), (.47, .040)],
    ]
    for row, (base, count) in enumerate(((.60, 6), (.96, 7), (1.61, 6))):
        for i in range(count):
            x = -1.0+2.0*i/(count-1)
            kind = (i*3+row) % 4
            size = (.62, .98, 1.12)[row]*(.78+.3*chance(i, row))
            if row == 0:
                size = .60+.12*chance(i)
            foot = v(x, base, .19)
            turn(foot, Y, [(h*size*1.25, r*size*1.25) for h, r in shapes[kind]], colours[(i+row*2) % 5], 18)
            ring(foot+Y*.008, .075*size, .010, gold, Y, 16)
    # A sunburst roundel and suspended drops fill the head of the window.
    hub = v(0, 2.13, .09)
    ring(hub, .21, .022, gold, Z, 32)
    disk(hub, .19, .02, glow_low, Z, 32)
    star(hub+Z*.03, .20, 12)
    for i, x in enumerate((-.96, -.68, -.40, .40, .68, .96)):
        drop = 2.02-.11*(i % 3)
        rod(v(x, 2.40, .18), v(x, drop+.10, .18), .006, gold, 6)
        turn(v(x, drop, .18), Y, [(-.15, .004), (-.10, .055), (-.02, .078), (.06, .050), (.10, .012)],
             colours[(i*2+1) % 5], 14)
        disk(v(x, drop+.11, .18), .022, .03, gold, Y, 8)
    commit("MuranoWindow")
    export("foundry_murano_window")


# ------------------------------------------------------------- Orbital Pavilion
def dome():
    """Closed copper vault with a glazed crown. Every bay is skinned."""
    cx, cy, a, b = 1.14, 8.28, 8.86, 5.8
    back, front, gap = -16.25, -9.72, .27

    def at(t, z, off=0):
        return v(cx+(a+off)*cos(t), cy+(b+off)*sin(t), z)

    zs = [back+(front-back)*k/8 for k in range(9)]
    for t0, t1 in ((0, pi/2-gap), (pi/2+gap, pi)):
        arc = [t0+(t1-t0)*j/26 for j in range(27)]
        grid([[at(t, z) for z in zs] for t in arc], dome_copper)
        grid([[at(t, z, -.11) for z in zs] for t in arc], cedar)
    crown = [pi/2-gap+2*gap*j/8 for j in range(9)]
    grid([[at(t, z, -.04) for z in zs] for t in crown], skylight)
    for j in range(0, 9, 2):
        tube([at(crown[j], z, -.05) for z in zs], .028, gold, 8)
    for k in range(0, 9, 2):
        tube([at(t, zs[k], -.05) for t in crown], .030, gold, 8)
    for j in range(0, 8, 2):
        for k in range(0, 8, 2):
            corners = [(j+1, k), (j+2, k+1), (j+1, k+2), (j, k+1), (j+1, k)]
            tube([at(crown[m], zs[n], -.05) for m, n in corners], .014, edge, 6)
    for t in (pi/2-gap, pi/2+gap):
        tube([at(t, z, -.04) for z in zs], .10, dome_copper, 12)
        tube([at(t, z, -.15) for z in zs], .036, gold, 8)
    whole = [pi*j/64 for j in range(65)]
    for k in (0, 2, 4, 6, 8):
        heavy = k == 8
        tube([at(t, zs[k], .03) for t in whole], .19 if heavy else .11, dome_copper, 14)
        tube([at(t, zs[k], -.17 if heavy else -.15) for t in whole], .072 if heavy else .048, gold, 10)
    for j in range(1, 14):
        t = pi*j/14
        if abs(t-pi/2) <= gap+.02:
            continue
        tube([at(t, z, -.135) for z in zs], .032, gold, 8)
        for k in (2, 4, 6):
            ball(at(t, zs[k], -.22), .082, edge, 10)
    for j in range(1, 20):
        ball(at(pi*j/20, front+.02, -.33), .095, light, 10)
        ring(at(pi*j/20, front+.02, -.33), .125, .016, gold, Z, 20)
    for t in (0, pi):
        tube([at(t, back-.1), at(t, front+.1)], .20, dome_copper, 14)
        tube([at(t, back-.1, .02)+Y*.20, at(t, front+.1, .02)+Y*.20], .06, gold, 10)
    peak = at(pi/2, -12.98, .12)
    turn(peak, Y, [(0, .72), (.16, .66), (.24, .34), (.62, .28), (.70, .42), (.86, .30), (1.02, .08),
                   (1.6, .035), (1.66, .002)], gold, 24)
    ball(peak+Y*.45, .24, glow_low, 14)
    ball(peak+Y*1.72, .09, light, 10)
    commit("ObservatoryDome")
    export("orbital_dome")


LIB_X = -4.89


def library_z(x):
    return -11.75+1.1*((x-LIB_X)/2.9)**2


def arch_outline(half, spring, rise, count=20):
    return [(half*cos(pi*i/count), spring+rise*sin(pi*i/count)) for i in range(count+1)]


def library():
    """Curved astronomers' library with lit alcoves, a gallery and a telescope."""
    for bay in range(3):
        x0 = LIB_X+(bay-1)*1.78
        lean = 2.2*(x0-LIB_X)/2.9**2
        u, f = v(1, 0, lean).normalized(), v(-lean, 0, 1).normalized()
        base = v(x0, 0, library_z(x0)+.12)

        def place(pu, y, pf):
            return base+u*pu+Y*y+f*pf

        outline = arch_outline(.75, 2.55, .80)
        shape = [(-.75, .02), (.75, .02)]+outline
        add([place(pu, y, -.44) for pu, y in shape], [tuple(range(len(shape)))],
            glow_low if bay == 1 else glow_mid)
        loop = shape+[shape[0]]
        grid([[place(pu, y, d) for pu, y in loop] for d in (-.44, .02)], walnut)
        grid([[place(pu, y, .02) for pu, y in outline], [place(pu*1.17, 3.74, .02) for pu, y in outline]], cedar)
        for side in (-1, 1):
            grid([[place(side*.75, y, .02) for y in (0, 2.55)], [place(side*.89, y, .02) for y in (0, 2.55)]], cedar)
            grid([[place(side*.75, 2.55, .02), place(side*.89, 2.55, .02)],
                  [place(side*.877, 3.74, .02), place(side*.89, 3.74, .02)]], cedar)
        tube([place(pu, y, .06) for pu, y in [(.75, 0)]+outline+[(-.75, 0)]], .046, gold, 10)
        tube([place(pu, y, .05) for pu, y in arch_outline(.83, 2.55, .92)], .022, edge, 8)
        ball(place(0, 3.50, .08), .085, light, 10)
        if bay != 1:
            for shelf in range(5):
                y = .20+shelf*.55
                bar(place(0, y, -.20), (1.48, .055, .40), cedar, u, Y)
                bar(place(0, y, .01), (1.48, .022, .022), gold, u, Y)
                at, i = -.69, 0
                while at < .66:
                    width = .065+.075*chance(i, shelf+bay*7)
                    height = .26+.19*chance(i+3, shelf*5+bay)
                    if shelf == 4 and abs(at) > .48:
                        height *= .55
                    if chance(i, shelf*11+bay+2) > .14:
                        paint = (jade, ruby, blue, ink, copper, bloom_deep, cream)[(i*3+shelf*5+bay) % 7]
                        bar(place(at+width/2, y+.028+height/2, -.20), (width-.012, height, .27), paint, u, Y)
                        bar(place(at+width/2, y+.028+height*.74, -.06), (width*.66, .025, .012), edge, u, Y)
                    at += width
                    i += 1
        else:
            bar(place(0, .30, -.12), (1.34, .30, .50), velvet, u, Y)
            bar(place(0, .80, -.34), (1.40, .66, .16), velvet, u, Y)
            tube([place(-.70+1.40*k/12, 1.13+.07*sin(pi*k/4)**2, -.34) for k in range(13)], .08, velvet, 10)
            for side in (-1, 1):
                tube([place(side*.70, .55, -.32), place(side*.70, .56, .12)], .115, velvet, 12)
                ball(place(side*.70, .56, .13), .085, gold, 10)
                ball(place(side*.34, .62, -.18), .17, bloom_deep if side < 0 else coral, 10, .75)
                for d in (-.30, .06):
                    rod(place(side*.62, 0, d), place(side*.62, .17, d), .035, gold, 8)
            window = place(0, 2.32, -.40)
            disk(window, .50, .02, ink, f, 40)
            ring(window+f*.02, .50, .055, gold, f, 48)
            ring(window+f*.02, .36, .012, edge, f, 40)
            disk(window+u*.10+Y*.06+f*.02, .17, .012, marble, f, 24)
            disk(window+u*.17+Y*.11+f*.03, .15, .012, ink, f, 24)
            for k in range(14):
                ball(window+u*(chance(k)-.5)*.72+Y*(chance(k, 4)-.5)*.72+f*.03, .016+.012*chance(k, 9), light, 6)
    for k in range(4):
        x = LIB_X-2.67+k*1.78
        foot = v(x, 0, library_z(x)+.22)
        turn(foot, Y, [(0, .17), (.20, .17), (.28, .115), (3.34, .095), (3.45, .15), (3.73, .18)], jade, 16)
        for y in (.22, 3.40, 3.66):
            ring(foot+Y*y, .15, .034, gold, Y, 20)
        rod(foot+v(0, 2.66, .10), foot+v(0, 2.66, .34), .028, gold, 8)
        ball(foot+v(0, 2.66, .37), .11, light, 12)
    # Gallery deck, curved brass balustrade and lamps.
    span = [LIB_X-2.80+5.60*i/28 for i in range(29)]
    # The front swells into a half-round balcony under the orrery's plinth.
    def lip(x):
        return library_z(x)+.78+.98*2.718281828**(-((x+5.49)/1.12)**2)

    sweep([[v(x, 3.73, lip(x)), v(x, 3.98, lip(x)),
            v(x, 3.98, library_z(x)-.62), v(x, 3.73, library_z(x)-.62)] for x in span], cedar)
    for y in (3.94, 3.76):
        tube([v(x, y, lip(x)+.01) for x in span], .040, gold, 10)
    for y, r, m in ((4.86, .050, gold), (4.42, .022, edge), (4.08, .022, gold)):
        tube([v(x, y, lip(x)-.08) for x in span], r, m, 10)
    for i in range(15):
        x = LIB_X-2.76+5.52*i/14
        foot = v(x, 3.98, lip(x)-.08)
        rod(foot, foot+Y*.90, .034, gold, 10)
        ball(foot+Y*.94, .062, edge, 8)
        if i % 3 == 1:
            ball(foot+Y*1.10, .10, light, 12)

    def ladder_foot(x):
        return v(x, .02, library_z(x)+1.02)

    def ladder_top(x):
        return v(x, 3.92, library_z(x)+.82)

    rails = (LIB_X+1.55, LIB_X+2.01)
    for x in rails:
        rod(ladder_foot(x), ladder_top(x), .033, gold, 10)
    for k in range(1, 10):
        rod(ladder_foot(rails[0]).lerp(ladder_top(rails[0]), k/10),
            ladder_foot(rails[1]).lerp(ladder_top(rails[1]), k/10), .022, edge, 8)
    for x, r, m in ((LIB_X+1.35, .31, blue), (LIB_X+2.30, .20, coral)):
        stand = v(x, 3.98, library_z(x)+.12)
        turn(stand, Y, [(0, r*.85), (.06, r*.75), (.12, .045), (.38, .035)], gold, 18)
        ball(stand+Y*(.38+r), r, m, 24)
        ring(stand+Y*(.38+r), r*1.22, .016, gold, v(.4, .8, .45), 40)
    joint = v(-2.75, 5.45, library_z(-2.75)+.02)
    for i in range(3):
        ray = radial(tau*i/3+.5, X, Z)
        rod(joint, v(joint.x, 3.99, joint.z)+ray*.52, .040, gold, 10)
    aim = v(.62, .48, .62).normalized()
    turn(joint, aim, [(-.82, .02), (-.80, .09), (-.46, .09), (-.45, .15), (.55, .19)], copper, 24)
    turn(joint, aim, [(.55, .19), (.60, .25), (.92, .25), (.92, .19), (.90, .02)], gold, 24)
    for h in (-.44, .02, .54):
        ring(joint+aim*h, .19 if h > 0 else .155, .030, gold, aim, 28)
    disk(joint+aim*.905, .185, .012, aqua, aim, 24)
    commit("LibraryGallery")

    # Warm arched study seen through the north reveal.
    z = -11.46
    for half, spring, rise, depth, paint in ((1.72, 2.40, 1.36, 0, glow_high), (1.30, 2.25, 1.10, .025, glow_mid),
                                             (.86, 2.05, .80, .05, glow_low)):
        shape = [(-half, .02), (half, .02)]+arch_outline(half, spring, rise, 24)
        add([v(x, y, z+depth) for x, y in shape], [tuple(range(len(shape)))], paint)
        tube([v(x, y, z+depth+.03) for x, y in [(half, 0)]+arch_outline(half, spring, rise, 24)+[(-half, 0)]],
             .048, gold, 10)
    emblem = v(0, 2.52, z+.13)
    ring(emblem, .56, .026, gold, Z, 56)
    ring(emblem, .44, .012, edge, Z, 48)
    star(emblem+Z*.02, .52, 16)
    for side in (-1, 1):
        foot = v(side*1.80, 0, z+.16)
        turn(foot, Y, [(0, .20), (.30, .20), (.40, .12), (3.55, .10), (3.70, .17), (3.94, .20)], jade, 18)
        for y in (.34, 3.60, 3.90):
            ring(foot+Y*y, .17, .036, gold, Y, 22)
        ball(v(side*1.50, 2.35, z+.30), .11, light, 12)
        rod(v(side*1.50, 2.35, z+.04), v(side*1.50, 2.35, z+.24), .025, gold, 8)
        for k, y in enumerate((.55, 1.05, 1.55)):
            bar(v(side*1.10, y, z+.14), (.52, .05, .22), cedar)
            for i in range(5):
                height = .22+.16*chance(i, k+side*3+5)
                bar(v(side*1.10-.20+i*.10, y+.03+height/2, z+.14), (.082, height, .17),
                    (jade, ruby, blue, copper, cream)[(i+k*2) % 5])
    bar(v(0, .66, z+.24), (1.10, .09, .40), gold)
    bar(v(0, .34, z+.24), (.94, .56, .30), jade)
    turn(v(0, .71, z+.24), Y, [(0, .17), (.05, .14), (.10, .035), (.34, .030)], gold, 18)
    ball(v(0, 1.30, z+.24), .25, blue, 24)
    ring(v(0, 1.30, z+.24), .32, .018, gold, v(.3, .85, .4), 40)
    commit("DoorAlcove")
    export("orbital_library")


def gate_arches():
    """Slender blossom-hung bridge arches. Legs at x = +/-1.793, origin on deck."""
    spring = 2.62
    hub = v(0, spring, 0)

    def path(radius, count=40):
        pts = [v(-radius, spring*i/6, 0) for i in range(6)]
        pts += [v(-radius*cos(pi*i/count), spring+radius*sin(pi*i/count), 0) for i in range(count+1)]
        return pts+[v(radius, spring*(5-i)/6, 0) for i in range(6)]

    def spoke(a):
        return v(-cos(a), sin(a), 0)

    for name, portal in (("ArchPortal", True), ("ArchSlim", False)):
        tube(path(1.793), .100 if portal else .062, pearl, 16)
        tube(path(1.632 if portal else 1.665), .042 if portal else .030, gold, 10)
        if portal:
            tube(path(1.945), .030, gold, 10)
        for i in range(1, 12):
            ray = spoke(pi*i/12)
            rod(hub+ray*1.65, hub+ray*(1.94 if portal else 1.79), .016, gold, 8)
            ball(hub+ray*(1.945 if portal else 1.80), .035 if portal else .028, edge, 8)
        for side in (-1, 1):
            foot = v(side*1.793, 0, 0)
            turn(foot, Y, [(0, .21), (.14, .21), (.22, .14), (.52, .11), (.62, .075)], jade, 20)
            ring(foot+Y*.14, .20, .035, gold, Y, 24)
            for y in (.95, spring):
                turn(foot+Y*y, Y, [(-.13, .075), (-.07, .125), (0, .145), (.07, .125), (.13, .075)], gold, 20)
            ball(foot+v(-side*.19, spring, 0), .085, light, 12)
        rod(v(0, spring+1.75, 0), v(0, spring+1.38, 0), .010, gold, 6)
        disk(v(0, spring+1.37, 0), .11, .07, gold, Y, 16)
        ball(v(0, spring+1.22, 0), .12, glow_low, 14)
        disk(v(0, spring+1.08, 0), .06, .05, gold, Y, 12)
        ball(v(0, spring+1.95, 0), .07, light, 10)
        vine = []
        for i in range(61):
            vine.append(hub+spoke(pi*(.06+.88*i/60))*(1.793+.11*sin(i*.9))+Z*.11*cos(i*.9))
        tube(vine, .016, turf, 6)
        for i in range(150 if portal else 110):
            a = pi*(.08+.84*chance(i, portal+1))
            if abs(a-pi/2) > 1.15 and i % 3:
                continue
            p = hub+spoke(a)*(1.78+.20*(chance(i, 3)-.5))+Z*.30*(chance(i, 5)-.5)
            ball(p, .028+.038*chance(i, 7), (bloom, bloom_deep, bloom_pale)[i % 3], 6)
        for i, a in enumerate((.62, .92, 2.20, 2.55)):
            start = hub+spoke(a)*1.72
            for k in range(8):
                ball(start+v(.02*sin(k), -.10*k, .03*cos(k*2)), .062-.005*k, (bloom, bloom_deep)[i % 2], 6)
        commit(name)
    export("orbital_arch")


def prism_star(c, outer, inner, depth, u, w, paint, points=5):
    face = u.cross(w).normalized()
    rim = [c+(u*cos(pi/2+tau*i/(points*2))+w*sin(pi/2+tau*i/(points*2)))*(outer if i % 2 == 0 else inner)
           for i in range(points*2)]
    for side in (-1, 1):
        peak = c+face*depth*side
        for i in range(points*2):
            add([rim[i], rim[(i+1) % (points*2)], peak], [(0, 1, 2)], paint)


def blossom(c, radius, count, seed, size=.14):
    for i in range(count):
        a = tau*chance(i, seed)
        h = 2*chance(i, seed+1)-1
        r = radius*chance(i, seed+2)**.33
        flat = max(0, 1-h*h)**.5
        p = c+v(cos(a)*flat*r, h*r*.62, sin(a)*flat*r)
        ball(p, size*(.6+.7*chance(i, seed+3)), (bloom, bloom_deep, bloom_pale, bloom)[i % 4], 7)


def carousel():
    """A floating blossom terrace: carousel, wisteria and a pocket observatory."""
    sides = 30
    rows = []
    for y, r in ((-.16, 5.62), (-.70, 5.30), (-1.55, 4.10), (-2.60, 3.20), (-3.75, 1.85), (-5.20, .12)):
        row = []
        for i in range(sides):
            a = tau*i/sides
            p = v(r*cos(a), y, r*sin(a))
            bump = 1+.22*rough(p, .55)+.10*rough(p, 1.7)
            row.append(v(p.x*bump, y+(.45*rough(p, .9) if y < -.2 else 0), p.z*bump))
        rows.append(row)
    grid(rows, lambda j, i: rock_lit if (i+j*2) % 5 == 0 else rock, True)
    for i in range(9):
        a = tau*i/9+.3
        root = v(2.6*cos(a), -2.2-.9*chance(i), 2.6*sin(a))
        length = .8+1.1*chance(i, 2)
        turn(root, -Y, [(0, .30), (length*.45, .26), (length, .004)], bloom_deep if i % 2 else aqua, 6)
    disk(v(0, -.08, 0), 5.68, .22, pearl, Y, 56)
    turn(O, Y, [(.03, 5.50), (.14, 4.95), (.14, 4.0), (.04, 3.45)], turf, 56)
    ring(v(0, .03, 0), 5.70, .085, gold, Y, 72)
    ring(v(0, -.20, 0), 5.64, .05, copper, Y, 72)
    for i in range(32):
        a = tau*i/32
        foot = v(5.48*cos(a), .03, 5.48*sin(a))
        rod(foot, foot+Y*.86, .036, gold, 8)
        ball(foot+Y*.92, .14 if i % 4 == 0 else .065, light if i % 4 == 0 else edge, 10)
    ring(v(0, .88, 0), 5.48, .045, gold, Y, 96)
    ring(v(0, .48, 0), 5.48, .022, edge, Y, 96)
    for i in range(150):
        a = tau*chance(i, 21)
        r = 4.45+.75*chance(i, 22)
        ball(v(r*cos(a), .20+.14*chance(i, 23), r*sin(a)), .08+.12*chance(i, 24),
             (bloom, turf, bloom_deep, turf, bloom_pale)[i % 5], 7)
    # Twisting wisteria.
    foot = v(-4.15, .05, -1.35)
    trunk = curve(foot, foot+v(-.9, 1.6, .5), foot+v(.7, 3.0, -.5), foot+v(.15, 4.9, .1), 20)
    tube(trunk, lambda f: .42-.27*f, bark, 14)
    twine = [p+v(.34*cos(k*.75), 0, .34*sin(k*.75))*(1-k/26) for k, p in enumerate(trunk)]
    tube(twine, lambda f: .14-.09*f, bark, 9)
    crown = trunk[-1]
    for i in range(7):
        a = tau*i/7
        tip = crown+v(cos(a)*(1.7+.5*chance(i)), .55+.5*chance(i, 1), sin(a)*(1.6+.4*chance(i, 2)))
        limb = curve(trunk[15], trunk[15]+v(cos(a)*.4, 1.0, sin(a)*.4), tip+Y*.6, tip, 10)
        tube(limb, lambda f: .15-.12*f, bark, 8)
        blossom(tip, 1.02, 36, i*9+3)
        for k in range(3):
            top = tip+v(.55*(chance(i, k)-.5), -.25, .55*(chance(k, i)-.5))
            for n in range(8):
                ball(top+v(.035*sin(n+i), -.17*n, .035*cos(n*2)), .10-.009*n, (bloom, bloom_deep)[k % 2], 6)
    blossom(crown+Y*.7, 1.35, 62, 101)
    # Pocket observatory with a lit drum and copper cupola.
    hut = v(4.05, .05, -1.55)
    turn(hut, Y, [(0, 1.18), (.14, 1.18), (.20, 1.06), (1.58, 1.06), (1.66, 1.22), (1.80, 1.18)], cream, 32)
    turn(hut, Y, [(1.80, 1.10), (2.22, .98), (2.62, .70), (2.90, .30), (2.96, .02)], dome_copper, 32)
    for y, r in ((.18, 1.10), (1.68, 1.22), (1.84, 1.12)):
        ring(hut+Y*y, r, .06, gold, Y, 40)
    for i in range(8):
        ray = radial(tau*i/8+.2, X, Z)
        side = Y.cross(ray)
        w = hut+ray*1.07+Y*.90
        bar(w, (.36, .72, .04), gold, side, Y)
        bar(w+ray*.03, (.26, .60, .03), glow_low, side, Y)
    aim = v(.45, .72, .52).normalized()
    turn(hut+Y*2.45, aim, [(.2, .17), (1.25, .20), (1.30, .25), (1.55, .25), (1.55, .02)], gold, 18)
    disk(hut+Y*2.45+aim*1.56, .19, .02, aqua, aim, 20)
    ball(hut+Y*3.20, .11, light, 10)
    commit("CarouselTerrace")

    turn(O, Y, [(.03, 3.20), (.24, 3.20), (.30, 3.02), (.40, 2.96), (.42, .02)], jade, 56)
    for y, r in ((.07, 3.22), (.24, 3.22), (.43, 2.94)):
        ring(v(0, y, 0), r, .06, gold, Y, 64)
    turn(O, Y, [(.42, .62), (.62, .48), (3.55, .44), (3.75, .64)], cream, 24)
    for i in range(8):
        ray = radial(tau*i/8, X, Z)
        side = Y.cross(ray)
        bar(ray*.47+Y*2.05, (.28, 1.9, .04), glow_mid, side, Y)
        ring(ray*.49+Y*3.05, .15, .022, gold, ray, 20)
    for i in range(8):
        a = tau*i/8+.22
        ray = radial(a, X, Z)
        tangent = Y.cross(ray)
        pole = ray*2.35
        rod(pole+Y*.42, pole+Y*3.62, .045, gold, 10)
        hub = pole+Y*(1.30+.34*sin(i*2.4))
        kind = i % 3
        if kind == 0:
            moon = [hub+(tangent*cos(t)+Y*sin(t))*.46 for t in [-2.55+4.0*k/20 for k in range(21)]]
            tube(moon, lambda f: .02+.17*sin(pi*f), pour if i % 2 else marble, 12)
        elif kind == 1:
            turn(hub, tangent, [(-.55, .02), (-.50, .16), (-.20, .23), (.22, .21), (.52, .12), (.72, .004)], cream, 18)
            turn(hub, tangent, [(.36, .175), (.54, .118), (.72, .004)], coral, 18)
            ball(hub+tangent*.10+ray*.21, .085, aqua, 10)
            for s in (-1, 1):
                add([hub-tangent*.48+Y*.15*s, hub-tangent*.68+Y*.46*s, hub-tangent*.14+Y*.20*s], [(0, 1, 2)], coral)
            ball(hub-tangent*.62, .11, thruster, 8)
        else:
            prism_star(hub, .50, .22, .13, tangent, Y, pour)
    crown = 16
    levels = ((3.45, 3.42), (3.86, 2.55), (4.45, 1.45), (5.30, .26))
    for i in range(crown):
        rows = [[v(r*cos(tau*(i+k/3)/crown), y-(.07*sin(pi*k/3) if r > 3 else 0), r*sin(tau*(i+k/3)/crown))
                 for k in range(4)] for y, r in levels]
        grid(rows, cream if i % 2 else velvet)
        a, b = rows[0][0], rows[0][-1]
        tip = (a+b)*.5-Y*.46
        add([a, b, tip], [(0, 1, 2)], velvet if i % 2 else cream)
        tube([a, tip, b], .024, gold, 6)
        tube([row[0] for row in rows], .030, gold, 8)
        ball(a-Y*.12, .095, light, 10)
    ring(v(0, 3.46, 0), 3.42, .05, gold, Y, 80)
    turn(O, Y, [(5.24, .38), (5.40, .30), (5.52, .10), (6.30, .045)], gold, 18)
    ball(v(0, 5.72, 0), .19, glow_low, 14)
    ring(v(0, 6.55, 0), .30, .04, edge, Z, 36)
    prism_star(v(0, 6.55, 0), .24, .10, .07, X, Y, pour)
    commit("Carousel")
    export("orbital_carousel_terrace")


# --------------------------------------------------------------- Aurora Finale
def glacier():
    """A melted, flowing ice grotto in pass-local space (x across, z along)."""
    half, pier, run, spring = 4.6, 2.4, 9.0, 7.7
    profile = [(0, .02), (.94, .08), (1.61, .44), (3.08, .60), (4.31, .52), (6.06, .36), (7.7, .12)]

    def radius_at(y):
        for (y0, r0), (y1, r1) in zip(profile, profile[1:]):
            if y <= y1:
                t = (y-y0)/(y1-y0)
                return r0+(r1-r0)*t*t*(3-2*t)
        return profile[-1][1]

    def inner(side, y, z):
        return max(4.62, half+radius_at(y)+.20*rough(v(side*3, y*.62, z*.5))
                   + .08*sin(z*2.7+y*.55+side)*min(1, y))

    def outer(side, y, z):
        return min(7.0, half+pier-radius_at(y)*.55-.05-.30*abs(rough(v(side*5, y*.45, z*.42))))

    def vault_at(a, z, outside):
        side = sin(a)
        blend = (side+1)*.5
        width = outer if outside else inner
        reach = width(-1, spring, z)*(1-blend)+width(1, spring, z)*blend
        if outside:
            rise = 4.05+.55*sin(z*.62+1.1)+.42*rough(v(a*1.6, z*.55, 8))+.24*sin(a*5+z*.7)
        else:
            rise = 2.42+.20*sin(z*.85)+.24*rough(v(a*2.3, z*.6, 3))+.07*sin(a*19+z*1.3)
        return v(reach*side, spring+rise*max(0, cos(a)), z)

    def lip(inside, outside, direction, seed):
        rows = []
        for k in range(8):
            t = k/7
            row = []
            for i, (p, q) in enumerate(zip(inside, outside)):
                bulge = .42*sin(pi*t)*(1+.45*rough(v(i*.23, t*2, seed), 1.0))
                row.append(p.lerp(q, t)+Z*direction*bulge)
            rows.append(row)
        return rows

    levels, stations = 30, 30
    for side in (-1, 1):
        start = 1.45 if side > 0 else 0.0
        ys = [spring*i/levels for i in range(levels+1)]
        zs = [start+(run-start)*k/stations for k in range(stations+1)]
        for outside in (False, True):
            width = outer if outside else inner
            grid([[v(side*width(side, y, z), y, z) for z in zs] for y in ys], ice_shell)
        for z, direction in ((start, -1), (run, 1)):
            grid(lip([v(side*inner(side, y, z), y, z) for y in ys],
                     [v(side*outer(side, y, z), y, z) for y in ys], direction, side+z), ice_shell)
    commit("BlueIcePiers", crease=1.2)

    arc = [-pi/2+pi*i/64 for i in range(65)]
    zs = [run*k/36 for k in range(37)]
    for outside in (False, True):
        grid([[vault_at(a, z, outside) for z in zs] for a in arc], ice_shell)
    for z, direction in ((0, -1), (run, 1)):
        grid(lip([vault_at(a, z, False) for a in arc], [vault_at(a, z, True) for a in arc], direction, 7+z),
             ice_shell)
    # Soft ribs swell along the soffit and a rolled crest rides the snow line.
    for z, r in ((2.6, .13), (5.2, .10), (7.4, .13)):
        tube([vault_at(a, z, False)+Y*.03 for a in arc[1:-1]], lambda f, r=r: r*(.35+sin(pi*f)), ice_shell, 12)
    for z, r in ((.35, .30), (4.4, .22), (8.65, .30)):
        tube([vault_at(a, z, True) for a in arc[2:-2]], lambda f, r=r: r*(.3+.7*sin(pi*f)), ice_shell, 14)
    commit("RimeVault", crease=1.2)

    def drip(root, length, r):
        turn(root, -Y, [(-.16, r*1.55), (.03, r*1.02), (length*.30, r*.62), (length*.58, r*.44),
                        (length*.78, r*.24), (length, .004)], ice_shell, 10)

    for z, direction in ((0, -1), (run, 1)):
        for i in range(30):
            a = -1.22+2.44*(i+.6*chance(i, z))/30
            if chance(i, z+4) < .28:
                continue
            root = vault_at(a, z, False).lerp(vault_at(a, z, True), .16)+Z*direction*.22
            length = min(root.y-7.28, .22+1.15*chance(i, z+9)**2.2)
            drip(root, length, .055+.085*chance(i, z+2))
    for i in range(34):
        a = -.95+1.9*chance(i, 41)
        root = vault_at(a, .7+7.6*chance(i, 43), False)+Y*.05
        drip(root, min(root.y-7.28, .2+.6*chance(i, 47)**2), .05+.07*chance(i, 53))
    commit("IceTeeth", crease=1.2)
    export("aurora_glacier_arch")


def soft_ridge(t, far):
    # Mirrors alps.gd::_ridge so that pines and chalets stay seated.
    offset = .73 if far else 2.22
    summits = 1-(sin(6*t+offset+.55*sin(8*t))**2+.012)**.5
    spine = 1-(sin(13*t-.71+1.31*sin(5*t))**2+.012)**.5
    broken = .62*cos(19*t+offset)+.38*sin(31*t+offset)
    s = min(1, max(0, (cos(t)-.90)/.10))
    saddle = s*s*(3-2*s)
    if far:
        return 17.6+15.8*summits+6.7*spine+broken-7.5*saddle
    return .6+9.7*summits+4.3*spine+broken*.59-2.6*saddle


def mountain_point(t, k, far):
    f = k/7
    crack = .60*cos(17*t-1.2*f)+.22*sin(39*t+.73*f)
    shift = (1-f)*.045*sin(16*t+f*3)
    rise = f if k <= 7 else 1-(k-7)*.35
    y = -19+(soft_ridge(t+shift, far)+19)*rise+sin(pi*rise)*(2.67*crack+1.52*cos(6*t-3.7*f))
    r = (63+28*f if far else 36.5+21*f)+3.82*sin(5*t+f)+2.36*cos(14*t-f*4)+1.47*crack
    return v(r*sin(t+shift), y, -r*cos(t+shift))


def peaks():
    sectors = 464
    for far, name in ((True, "AlpineRidgeFar"), (False, "AlpineRidgeNear")):
        rows = [[mountain_point(tau*i/sectors, k*.5, far) for i in range(sectors)] for k in range(19)]
        grid(rows, alpine, True)
        if not far:
            grid([[v(0, -16, 0)]*sectors, rows[0]], alpine, True)
        commit(name, crease=1.0)
    export("aurora_peaks")


def cart_vane():
    """Porter's brass luggage cart and a wind-vane clock, each on its own feet."""
    for x in (-.74, .74):
        for z in (-.38, .38):
            hub = v(x, .17, z)
            ring(hub, .125, .085, ink, Z, 28)
            disk(hub, .075, .10, gold, Z, 16)
            rod(hub, hub+Y*.16, .035, gold, 8)
    bar(v(0, .36, 0), (1.86, .12, .96), gold)
    bar(v(0, .44, 0), (1.70, .07, .80), velvet)
    for x in (-.86, .86):
        hoop = [v(x, .40, -.40), v(x, 1.70, -.40)]
        hoop += [v(x, 1.70+.40*sin(pi*i/14), -.40*cos(pi*i/14)) for i in range(1, 15)]
        hoop += [v(x, .40, .40)]
        tube(hoop, .040, gold, 10)
        ball(v(x, 2.17, 0), .085, edge, 12)
        for y in (.9, 1.45):
            rod(v(x, y, -.40), v(x, y, .40), .018, gold, 8)
    rod(v(-.86, 2.10, 0), v(.86, 2.10, 0), .034, gold, 10)

    def trunk(c, size, paint):
        w, h, d = size
        bar(c, size, paint)
        for dx in (-w*.28, w*.28):
            bar(c+X*dx, (.075, h+.018, d+.018), gold)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    ball(c+v(sx*(w/2-.035), sy*(h/2-.035), sz*(d/2-.02)), .045, edge, 8)
        bar(c+Z*(d/2+.008), (.16, .09, .02), edge)

    trunk(v(-.04, .72, 0), (1.42, .50, .70), wine)
    trunk(v(-.14, 1.17, .02), (1.12, .40, .62), trunk_teal)
    trunk(v(.02, 1.51, -.01), (.84, .28, .54), leather)
    turn(v(.53, 1.38, .02), Y, [(0, .20), (.30, .20), (.32, .22), (.38, .22), (.40, .02)], cream, 24)
    ring(v(.53, 1.54, .02), .205, .028, ruby, Y, 28)
    tube([v(-.11+.19*cos(pi*i/10), 1.65+.11*sin(pi*i/10), 0) for i in range(11)], .024, gold, 8)
    rod(v(.62, 2.10, 0), v(.62, 1.92, 0), .010, gold, 6)
    ball(v(.62, 1.84, 0), .09, light, 12)
    commit("LuggageCart")

    turn(O, Y, [(0, .46), (.20, .46), (.26, .38), (.62, .34), (.70, .42), (.78, .40), (.86, .15)], jade, 8)
    for y, r in ((.05, .47), (.22, .46), (.72, .43)):
        ring(v(0, y, 0), r, .040, gold, Y, 8)
    ring(v(0, .44, .34), .16, .022, gold, Z, 28)
    star(v(0, .44, .345), .15, 8, False)
    turn(O, Y, [(.84, .15), (1.00, .10), (2.38, .085), (2.50, .14), (2.60, .08)], jade, 20)
    for y in (.98, 1.70, 2.42):
        ring(v(0, y, 0), .13, .035, gold, Y, 24)
    for i in range(8):
        ray = radial(tau*i/8, X, Z)
        rod(ray*.098+Y*1.02, ray*.088+Y*2.34, .011, gold, 6)
    hub = v(0, 3.14, 0)
    disk(hub, .56, .42, gold, Z, 48)
    for s in (-1, 1):
        face = hub+Z*s*.22
        disk(face, .47, .04, marble, Z, 48)
        ring(face+Z*s*.03, .49, .05, copper, Z, 56)
        for i in range(12):
            ray = radial(tau*i/12)
            strut(face+Z*s*.028+ray*(.34 if i % 3 == 0 else .38), face+Z*s*.028+ray*.44, .030, .012, ink)
        strut(face+Z*s*.040, face+Z*s*.040+radial(2.62)*.24, .045, .014, ink)
        strut(face+Z*s*.052, face+Z*s*.052+radial(.52)*.36, .030, .014, ink)
        disk(face+Z*s*.066, .045, .03, gold, Z, 12)
    turn(O, Y, [(3.66, .17), (3.76, .12), (3.84, .035), (4.62, .030)], gold, 16)
    for axis in (X, Z):
        rod(v(0, 3.92, 0)-axis*.42, v(0, 3.92, 0)+axis*.42, .016, gold, 8)
        for s in (-1, 1):
            ball(v(0, 3.92, 0)+axis*.44*s, .045, edge, 8)
    rod(v(-.62, 4.20, 0), v(.62, 4.20, 0), .022, gold, 8)
    add([v(-.84, 4.20, 0), v(-.60, 4.33, 0), v(-.60, 4.07, 0)], [(0, 1, 2)], gold)
    flag = [[v(.26+k*.13, y+.035*sin(k*1.5), .05*sin(k*1.2)) for y in (4.20-.17*(1-k/8), 4.20+.17*(1-k/8))]
            for k in range(8)]
    grid(flag, coral)
    commit("WindVaneClock")

    centre = v(0, 4.62, .10)
    disk(centre, .075, .12, gold, Z, 16)
    for i in range(4):
        ray = radial(tau*i/4+.3)
        side = Z.cross(ray)
        add([centre+ray*.06-side*.035, centre+ray*.40-side*.15+Z*.045, centre+ray*.45+side*.05,
             centre+ray*.06+side*.035], [(0, 1, 2, 3)], pour)
        rod(centre, centre+ray*.20, .020, gold, 6)
    commit("VanePropeller", centre)
    export("aurora_cart_vane")


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    only = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    for build in (press, gantry, orrery, shuttle, pavilion, vault, overhead_crane, casting_table, murano_window,
                  dome, library, gate_arches, carousel,
                  glacier, peaks, cart_vane):
        if not only or build.__name__ in only:
            build()

