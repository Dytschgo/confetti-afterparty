"""Blender 5.3 theatre and station exhibits, authored in Godot metres (+Y up).
Run with --background --factory-startup --python scripts/blender/hero_express_neon.py
Optionally pass one or more asset stems after -- to rebuild a subset.
"""
import sys
from pathlib import Path
from math import pi, tau, cos, sin, sqrt

import bpy
from mathutils import Vector as V, Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
from prop_mesh import material, point

OUT = HERE.parents[1] / "assets/props/rebuild"
OUT.mkdir(parents=True, exist_ok=True)
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
SIDES = (-1, 1)

brass = material("Burnished brass", "e99432", .62, .24, .24)
gold = material("Champagne edge", "ffce67", .54, .20, .38)
ink = material("Blued steel", "141629", .36, .29)
wine = material("Oxblood lacquer", "861336", .29, .24, .09)
teal = material("Mallard enamel", "09605a", .34, .23, .10)
ruby = material("Velvet", "bf2042", .05, .6)
wood = material("Rosewood", "662b22", .12, .36)
light = material("Frosted amber", "ffae46", .02, .34, 1.36)
bulb = material("Gaslight", "ffe6a0", .04, .26, 2.1)
cyan = material("Ice neon", "11ebff", .09, .25, 1.65)
pink = material("Cherry neon", "ff176d", .09, .25, 1.55)
chrome = material("Blue chrome", "c3daf7", .72, .16, .22)
leather = material("Graphite", "26273e", .05, .56)
violet = material("Iridescent violet", "512698", .35, .23, .16)
yellow = material("Taxi yellow", "ffab09", .28, .22, .18)
glass = material("Playfield glass", "77c7ff", .14, .11)
glass.node_tree.nodes.get("Principled BSDF").inputs["Alpha"].default_value = .115
glass.surface_render_method = 'BLENDED'
rubber = material("Satin rubber", "11121c", .03, .53)
bristles = material("Dark horsehair", "53443c", .02, .79)
linen = material("Ivory linen", "f5cf98", .02, .75)
moor = material("Alpine meadow", "455948", .04, .81)
fir = material("Spruce needles", "173b36", .04, .73)
slate = material("Slate tile", "283f63", .14, .59)
granite = material("Weathered stone", "716980", .04, .74)

# Accumulate disconnected parts into a single mesh, one primitive per finish.
vertices, faces, finishes, smooth = [], [], [], []
matrix = Matrix.Identity(4)


def surface(pts, polys, mat, soft=False):
    base = len(vertices)
    vertices.extend(point(matrix @ V(p)) for p in pts)
    for f in polys:
        faces.append(tuple(base + i for i in f))
        finishes.append(mat)
        smooth.append(soft)


def skin(rows, mat, cap=True, soft=True, loop=False):
    """Connect counterclockwise rings, from the back cap to the front cap."""
    n = len(rows[0])
    quads = []
    for j in range(len(rows) if loop else len(rows)-1):
        a, b = j*n, ((j+1) % len(rows))*n
        quads.extend((a+i, a+(i+1)%n, b+(i+1)%n, b+i) for i in range(n))
    surface([p for row in rows for p in row], quads, mat, soft)
    if cap:
        surface(rows[0], [reversed(range(n))], mat)
        surface(rows[-1], [range(n)], mat)


def turned(p, axis, profile, mat, n=24, hollow=False):
    axis = V(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    radial = [u*cos(tau*i/n) + v*sin(tau*i/n) for i in range(n)]
    skin([[V(p)+axis*h+d*r for d in radial] for r, h in profile], mat, not hollow, True, hollow)


def disk(p, axis, r, depth, mat, n=20, bevel=0):
    h = depth/2
    b = min(bevel, h*.8, r*.6)
    shape = [(r-b,-h), (r,-h+b), (r,h-b), (r-b,h)] if b else [(r,-h), (r,h)]
    turned(p, axis, shape, mat, n)


def ring(p, axis, r, w, mat, n=28, m=6):
    turned(p, axis, [(r+w*cos(i*tau/m), w*sin(i*tau/m)) for i in range(m)], mat, n, True)


def rod(a, b, r, mat, n=8):
    a, b = V(a), V(b)
    disk((a+b)/2, b-a, r, (b-a).length, mat, n)


def pipe(path, r, mat, sides=6):
    path = list(map(V, path))
    u = (path[1]-path[0]).orthogonal().normalized()
    rows = []
    for j, p in enumerate(path):
        d = (path[min(j+1,len(path)-1)]-path[max(j-1,0)]).normalized()
        v = d.cross(u).normalized()
        u = v.cross(d)
        rows.append([p+r*(u*cos(i*tau/sides)+v*sin(i*tau/sides)) for i in range(sides)])
    skin(rows, mat)


def rounded(w, h, r, n=3):
    if not r:
        return [(w/2,h/2), (-w/2,h/2), (-w/2,-h/2), (w/2,-h/2)]
    r = min(r, w*.49, h*.49)
    return [(sx*(w/2-r)+r*cos((i+j/n)*pi/2), sy*(h/2-r)+r*sin((i+j/n)*pi/2))
            for i,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]) for j in range(n+1)]


def plate(p, outline, d, mat, u=X, v=Y):
    axis = u.cross(v)
    skin([[V(p)+x*u+y*v+axis*h for x,y in outline] for h in (-d/2,d/2)], mat, soft=False)


def box(p, size, mat, r=0, rot=None):
    w, h, d = size
    u, v = (rot@X,rot@Y) if rot else (X,Y)
    if not r:
        plate(p,rounded(w,h,0),d,mat,u,v)
        return
    b = min(d*.22,r*.46)
    rows = []
    for z,k in [(-d/2,b),(-d/2+b,0),(d/2-b,0),(d/2,b)]:
        rows.append([V(p)+u*x+v*y+u.cross(v)*z for x,y in rounded(w-2*k,h-2*k,r-k)])
    skin(rows,mat)


def star(p, r, mat, depth=.03):
    plate(p, [(cos(pi/2+i*pi/5)*r*(.46 if i%2 else 1), sin(pi/2+i*pi/5)*r*(.46 if i%2 else 1))
              for i in range(10)], depth, mat)


def arch(x,y,z,w,h,rise,mat,depth=.05):
    a = [(w/2*cos(pi*i/12), h+rise*sin(pi*i/12)) for i in range(13)]
    plate((x,y,z),[(-w/2,0),(w/2,0)]+a,depth,mat)


def globe(p, r, mat):
    profile = [(r*cos(i*pi/24),r*sin(i*pi/24)) for i in range(-11,12)]
    turned(p,Y,profile,mat,28)


def table_lamp(x, y, z, size=1):
    disk((x,y+.016*size,z),Y,.101*size,.032*size,brass,16,.009*size)
    turned((x,y,z),Y,[(r*size,h*size) for r,h in
                        [(.034,.018),(.028,.065),(.022,.205),(.058,.233)]],gold,14)
    turned((x,y,z),Y,[(r*size,h*size) for r,h in
                        [(.127,.208),(.120,.24),(.074,.338),(.058,.351)]],bulb,20)
    ring((x,y+.213*size,z),Y,.125*size,.013*size,brass,20)


def roof(x,y,length,r,h,mat):
    # Elliptical barrel vault with rolled, gilded eaves and transverse ribs.
    shape = [(r*cos(i*pi/20),h*sin(i*pi/20)) for i in range(21)]
    plate((x,y,0),shape,length,mat,-Z,Y)
    for s in SIDES:
        rod((x-length/2,y,s*r),(x+length/2,y,s*r),.048,gold)
        pipe([(x+s*(length/2-.03),y+b,-a) for a,b in shape],.045,brass)


def wheels(x, r, drive):
    for side in SIDES:
        p = V((x,r,side*.99))
        out = Z*side
        disk(p,Z,r,.26,ink,28,.035)
        disk(p+out*.13,Z,r*.85,.028,wine,24)
        ring(p+out*.15,Z,r*.87,.033,gold,24,5)
        hub = p+out*.17
        if drive:
            for i in range(12):
                t = tau*i/12
                rod(hub,hub+(X*cos(t)+Y*sin(t))*r*.81,.038,brass,6)
        disk(hub,Z,r*.28,.12,brass,12)
        disk(hub+.07*out,Z,r*.16,.04,ink,12)


def locomotive():
    box((.14,1.16,0),(8.92,.53,1.84),ink,.09)
    box((.19,1.52,0),(9.02,.17,2.66),wine,.07)
    for x in [-1.52,.12,1.76]:
        wheels(x,.79,True)
    for x in [-3.28,3.69]:
        box((x,.825,0),(1.81,.488,1.986),ink,.084)
    for x in [-3.77,-2.79,3.21,4.17]:
        wheels(x,.45,False)
    for s in SIDES:
        rod((-4.28,1.58,1.33*s),(4.69,1.58,1.33*s),.047,gold)
        rod((-3.89,2.68,.98*s),(2.76,2.68,.98*s),.044,gold)
        for x in [-3.61,-2.1,-.53,1,2.52]:
            rod((x,2.68,.83*s),(x,2.68,1.01*s),.061,brass)
        disk((-2.94,.92,1.11*s),X,.295,1.02,teal,16,.05)
        for x in [-3.44,-2.44]:
            disk((x,.92,1.11*s),X,.308,.08,gold,16)
        rod((-2.5,.91,1.26*s),(-1.52,.56,1.30*s),.072,chrome)
        rod((-1.52,.56,1.30*s),(1.76,.56,1.30*s),.087,brass)
        for x in [-1.52,.12,1.76]:
            disk((x,.56,1.31*s),Z,.142,.18,gold,12)
            disk((x,.56,1.415*s),Z,.077,.05,ink,6)
    # Boiler, smokebox, steam domes, whistle and stovepipe.
    disk((-.24,2.47,0),X,.943,5.89,teal,40,.08)
    disk((-3.52,2.47,0),X,.976,1.21,ink,40,.065)
    for x in [-4.07,-3.04,-2.83,-1.51,-.19,1.13,2.45]:
        disk((x,2.47,0),X,.99,.092,brass,32,.014)
        ring((x-.035,2.47,0),X,.985,.021,gold,32)
    disk((-4.135,2.47,0),X,.836,.14,wine,36,.036)
    ring((-4.21,2.47,0),X,.748,.041,brass,36)
    for i in range(12):
        a = tau*i/12
        disk((-4.23,2.47+.649*sin(a),.649*cos(a)),X,.046,.048,gold,8)
    disk((-4.36,2.47,0),X,.493,.39,brass,24,.06)
    disk((-4.57,2.47,0),X,.405,.09,bulb,28,.04)
    ring((-4.61,2.47,0),X,.431,.048,gold)
    turned((-3.45,3.29,0),Y,[(.47,0),(.31,.24),(.28,.75),(.51,1.12),(.52,1.26)],ink)
    for y,r in [(3.48,.38),(4.38,.52),(4.56,.56)]:
        disk((-3.45,y,0),Y,r,.079,gold,24,.022)
    disk((-3.45,4.61,0),Y,.431,.04,ink,24)
    for x,mat in [(-1.78,wine),(.76,brass)]:
        turned((x,3.26,0),Y,[(.47,0),(.43,.22),(.39,.28),(.39,.59),(.36,.7),(.23,.82),(.08,.86)],mat)
        for y,r in [(3.53,.423),(3.85,.40),(4.13,.102)]:
            ring((x,y,0),Y,r,.032,gold,20)
    disk((1.96,3.71,0),Y,.105,.86,brass,14)
    disk((1.96,4.07,0),Y,.16,.081,gold,14)
    # Cab with arched sidelights and raised roof.
    box((3.64,2.6,0),(2.22,2.1,2.45),wine,.12)
    roof(3.61,3.64,2.66,1.42,.61,ink)
    for s in SIDES:
        for x in [3.16,4.09]:
            arch(x,2.41,1.24*s,.82,.71,.31,gold)
            arch(x,2.48,1.273*s,.68,.62,.25,light)
            box((x,2.91,1.31*s),(.045,.82,.045),wood)
        for x in [2.61,4.67]:
            rod((x,1.62,1.23*s),(x,3.65,1.23*s),.061,brass)
        for y in [1.74,2.29,3.56]:
            box((3.63,y,1.236*s),(2.1,.047,.07),gold)
        star((3.64,2.01,1.266*s),.23,gold)
        for i in range(3):
            box((4.36,.42+i*.28,s*1.17),(.69,.082,.41),brass)
    box((-4.24,1.29,0),(.34,.37,2.81),wine,.06)
    for i in range(-6,7):
        z = .208*i
        rod((-4.36,1.23,z),(-5.06+abs(z)*.35,.16,z*1.09),.055,gold)
    pipe([(-4.6,.16,-1.41),(-5.09,.16,0),(-4.6,.16,1.41)],.091,brass)
    for z in [-1.04,1.04]:
        disk((-4.49,1.36,z),X,.179,.21,brass,16)
        disk((-4.61,1.36,z),X,.124,.038,light,16)


def pullman():
    box((0,.89,0),(10.20,.35,2.50),ink,.1)
    for x in [-4.01,-2.89,2.89,4.01]:
        wheels(x,.46,False)
    for k in SIDES:
        box((k*3.45,.63,0),(2.281,.38,2.149),ink,.116)
        for s in SIDES:
            box((k*3.45,.631,1.081*s),(.399,.123,.092),brass)
    # Open through the window belt. The roofs, sills and moulded piers
    # form the shell, with the booths and rosewood fittings well behind it.
    box((0,1.34,0),(9.77,.81,2.34),wine,.105)
    box((0,1.01,0),(9.68,.128,2.28),wood,.035)
    roof(0,3.51,10.07,1.413,.58,wine)
    box((0,4.02,0),(8.97,.23,1.45),teal,.086)
    roof(0,4.116,9.20,.85,.21,ink)
    for x in [-4.83,4.83]:
        box((x,2.255,0),(.235,2.53,2.352),wine,.06)
    for s in SIDES:
        for y in [1.01,1.14,1.74,1.81,3.48]:
            box((0,y,1.19*s),(9.75,.061,.085),gold if y in [1.14,1.81,3.48] else brass)
        for i in range(8):
            x = (i-3.5)*1.17
            z = 1.19*s
            # Wide, open arched windows with real spandrels.
            archline = [(x+.521*cos(j*pi/16),2.94+.488*sin(j*pi/16),z) for j in range(17)]
            pipe([(x+.521,1.783,z),*archline,(x-.521,1.783,z)],.034,gold,8)
            for j in range(16):
                a, b = archline[j:j+2]
                surface([a,b,(b[0],3.525,z),(a[0],3.525,z)],[(3,2,1,0) if s>0 else (0,1,2,3)],wine)
            box((x-.585,2.636,z),(.129,1.79,.128),wine,.028)
            box((x-.586,2.57,z+s*.073),(.035,1.43,.042),brass,.009)
            box((x,1.807,z), (1.087,.081,.188),gold,.026)
            box((x,4.044,s*.76),(.89,.075,.034),light)
            for side in SIDES:
                # Drapes fold back against the stile so the sightline is clear.
                for fold in range(4):
                    dx = side*(.34+.042*fold)
                    pipe([(x+dx,3.415,z-s*.07),(x+dx+side*.045,2.88,z-s*.133),
                          (x+dx+side*.10,2.578,z-s*.07),(x+dx+side*.075,1.901,z-s*.086)],
                         .033,ruby if fold%2 else wine,6)
                ring((x+side*.454,2.59,z-s*.07),Y,.072,.014,gold,12)
            if i in [1,3,4,6]:
                box((x,1.46,z),(.267,.267,.04),brass,rot=Matrix.Rotation(pi/4,3,'Z'))
                box((x,1.46,z+s*.025),(.159,.159,.04),teal,rot=Matrix.Rotation(pi/4,3,'Z'))

    for i in range(4):
        x = (i-1.5)*2.34
        for s in SIDES:
            z = s*.67
            for side in SIDES:
                bx = x+side*.826
                box((bx,1.49,z),(.29,.56,.8),wood,.06)
                box((bx-side*.127,1.633,z),(.401,.192,.827),ruby,.084)
                box((bx+side*.019,2.005,z),(.206,.743,.799),wine,.082)
                for pleat in range(6):
                    box((bx-side*.094,1.999,z+(pleat-2.5)*.111),(.103,.691,.137),
                        ruby,.047,Matrix.Rotation(side*.108,3,'Z'))
                rod((bx-side*.137,1.723,z-.386),(bx-side*.137,1.723,z+.386),.014,gold)
            disk((x,1.597,z),Y,.054,.745,brass,14)
            box((x,1.973,z),(.551,.099,.622),wood,.086)
            box((x,2.025,z),(.462,.019,.541),linen,.076)
            table_lamp(x,2.035,z+s*.102,.86)
            disk((x-.156,2.055,z-s*.118),Y,.057,.023,teal,16,.006)
    for x in [-3.45,-1.15,1.15,3.45]:
        disk((x,3.397,0),Y,.184,.122,brass,20,.031)
        disk((x,3.312,0),Y,.136,.12,bulb,20,.034)
    for s in SIDES:
        for k in SIDES:
            pipe([(4.729*k,1.19,1.21*s),(4.827*k,1.25,1.396*s),(4.827*k,2.49,1.396*s),
                  (4.729*k,2.578,1.21*s)],.044,gold)
            box((4.88*k,.69,s*.98),(.399,.078,.72),brass)
        box((s*4.902,2.194,0),(.09,2.31,1.26),wood)
        box((s*4.958,2.57,0),(.053,1.038,.891),light)
        box((s*4.99,2.57,0),(.039,1.054,.062),brass)
        disk((5.01*s,.79,0),X,.194,.28,ink,12)


def kiosk():
    # Octagonal ticket office. The raised counter leaves a deep service opening.
    for y,r,h,mat in [(.11,1.48,.22,brass),(.59,1.38,.82,wood),(1.06,1.49,.13,gold),
                      (1.16,1.51,.10,wood),(2.89,1.45,.21,teal),(3.06,1.62,.16,brass)]:
        disk((0,y,0),Y,r,h,mat,16,.032)
    for i in range(8):
        a = tau*i/8
        u, v = X*cos(a)-Z*sin(a), Z*cos(a)+X*sin(a)
        for radius,width,ht,mat in [(1.367,.943,.674,brass),(1.398,.871,.587,teal)]:
            plate(v*radius+Y*.61,rounded(width,ht,.116),.055,mat,u,Y)
        plate(v*1.435+Y*.61,[(0,-.172),(.136,0),(0,.172),(-.136,0)],.027,gold,u,Y)
        p = v*1.28 + u*.531
        disk(p+Y*2.03,Y,.068,1.81,brass,10)
        for y in [1.252,2.651,2.779]:
            disk(p+Y*y,Y,.113,.097,gold,10)
        pipe([v*1.29+u*(.524*cos(j*pi/12))+Y*(2.348+.414*sin(j*pi/12)) for j in range(13)],.042,gold)
        if i:
            plate(v*1.229+Y*1.946,rounded(.974,1.469,.217),.045,light,u,Y)
            rod(v*1.27+Y*1.23,v*1.27+Y*2.711,.038,wood)
            rod(v*1.27-u*.52+Y*2.332,v*1.27+u*.52+Y*2.332,.039,wood)
        disk(v*1.485+Y*2.91,v,.068,.119,bulb,10)
    box((0,1.885,-.241),(.948,1.41,.14),wood,.086)
    for x in [-.326,.326]:
        disk((x,1.393,1.014),Y,.035,.37,brass,10)
        turned((x,1.523,1.014),Y,[(.179,0),(.086,.204)],bulb,12)
    box((0,1.308,1.244),(.384,.187,.271),teal,.035)
    box((0,1.427,1.213),(.292,.113,.13),brass,.026)
    for i in range(5):
        disk(((i-2)*.061,1.348,1.39),Z,.022,.045,gold,8)
    profile = [(1.54,3.12),(1.47,3.29),(1.23,3.57),(.87,3.79),(.37,3.95),(.09,4.07)]
    turned((0,0,0),Y,profile,teal,32)
    for i in range(12):
        v = X*cos(i*tau/12)+Z*sin(i*tau/12)
        pipe([v*r+Y*h for r,h in profile],.037,gold)
    turned((0,4.02,0),Y,[(.20,0),(.081,.14),(.154,.26),(.02,.58)],brass,16)
    # Flanking scroll brackets and a Roman clock at the crown.
    center = V((0,3.61,1.519))
    for s in SIDES:
        pipe([center+X*s*(.91+(.32-.23*j/24)*cos(j*tau/19))
              +Y*(-.14+(.32-.23*j/24)*sin(j*tau/19)) for j in range(25)],.042,gold)
    for z,r,h,mat in [(0,.824,.241,brass),(.122,.763,.086,ink),(.179,.692,.061,bulb)]:
        disk(center+Z*z,Z,r,h,mat,48,.021)
    for r in [.412,.721,.817]:
        ring(center+Z*.212,Z,r,.021,brass,40)
    for i,roman in enumerate(("XII","I","II","III","IV","V","VI","VII","VIII","IX","X","XI")):
        a = i*tau/12
        p = center + (X*sin(a)+Y*cos(a))*.552 + Z*.227
        for j,c in enumerate(roman):
            b = p+X*(j-(len(roman)-1)/2)*.081
            if c == "I":
                box(b,(.024,.155,.021),ink)
            else:
                for k in SIDES:
                    rod(b+Y*.074+X*k*.037,b-Y*.074-X*k*(.037 if c=="X" else 0),.013,ink,5)
    for a,r in [(-.17,.565),(.023,.388)]:
        rod(center+Z*.269,center+Z*.269+(X*sin(a)+Y*cos(a))*r,.024,ink)
    disk(center+Z*.29,Z,.078,.067,brass,16)


def stage_mic():
    global matrix
    for y,r,h,mat in [(.084,1.33,.168,ink),(.19,1.28,.052,cyan),(.291,1.15,.156,brass),
                      (.398,1.101,.068,pink),(.481,.95,.104,ink),(.551,.767,.074,gold)]:
        disk((0,y,0),Y,r,h,mat,40,.024)
    for s in SIDES:
        # Each plume is swept around a cambered section and tapers to a point.
        for i in range(5):
            rows, edge = [], []
            for j in range(21):
                t = j/20
                p = V((s*(.48+(5.64-i*.402)*t), .29+(3.62-.68*i)*(1-(1-t)**1.6)+.21*t,
                       -.26+.282*sin(t*pi)+.082*i-.23*t))
                h = .021+(.148+.124*t)*sin(pi*t)**.46
                curve = (Y*.86-X*s*.46).normalized()
                rows.append([p+curve*h*cos(a*pi/4)+Z*s*h*.561*sin(a*pi/4) for a in range(8)])
                edge.append(p+curve*h*.812+Z*h*.361)
            skin(rows,brass if i%2 else gold)
            pipe(edge,.031,gold if i%2 else brass)
            if i in [0,4]:
                pipe([row[4] for row in rows],.026,pink if i else cyan)
        for j in range(3):
            ring((s*(.94+j*.307),.76+j*.285,-.031),Z,.126,.03,gold,14)
    # Tilt just the capsule and pivot, keeping the plinth level.
    matrix = Matrix.Translation((0,.52,.19)) @ Matrix.Rotation(-.195,4,'Z')
    turned((0,0,0),Y,[(.39,0),(.32,.19),(.242,.46),(.316,.62),(.284,.943)],brass)
    disk((0,.56,0),Z,.195,.73,ink,20)
    disk((0,.56,.378),Z,.132,.072,gold,20)
    head = Y*2.16
    turned(head,Y,[(.565,-1.38),(.855,-1.31),(1.023,-1.026),(1.023,1.026),
                   (.855,1.31),(.565,1.38)],ink,40)
    for i in range(-4,5):
        disk(head+Y*i*.239,Y,1.066,.122,chrome,40,.031)
        ring(head+Y*(i*.239+.048),Y,1.059,.023,gold,40)
    for j in range(-4,5):
        radial = X*sin(j*.35)+Z*cos(j*.35)
        rod(head+radial*1.018-Y*1.03,head+radial*1.018+Y*1.03,.028,chrome,8)
    for s in SIDES:
        cap = [(.994,1.026),(1.058,1.098),(.98,1.264),(.863,1.37),(.653,1.432),(.42,1.441)]
        turned(head,Y*s,cap,brass,40)
        for j in range(-3,4):
            d = X*sin(j*.331)+Z*cos(j*.331)
            pipe([head+d*(r+.003)+Y*s*h for r,h in cap[1:]],.044,ink)
        box(head+X*s*1.044,(.133,2.19,.212),gold,.063)
        disk(head+X*s*1.08,X,.237,.174,brass,24,.043)
        disk(head+X*s*1.178,X,.135,.05,pink,20)
    box(head+Z*1.067,(.172,2.192,.115),gold,.059)
    disk(head+Z*1.156,Z,.312,.127,brass,24,.03)
    disk(head+Z*1.232,Z,.243,.061,ink,24)
    star(head+Z*1.297,.22,bulb,.071)
    matrix = Matrix.Identity(4)


def pinball():
    global matrix
    for s in SIDES:
        for j in SIDES:
            foot = V((s*.498,.052,.84*j))
            rod(foot,(s*.415,.928,j*.706),.049,chrome,10)
            disk(foot,Y,.083,.099,ink,12)
            disk(foot+Y*.069,Y,.062,.038,pink,12)
    box((0,.749,0),(1.079,.286,1.97),violet,.064)
    for s in SIDES:
        pipe([(.553*s,.664+.12*sin(j*pi/16),.484-j*.083) for j in range(17)],.016,pink if s<0 else cyan)
        for j in range(4):
            plate((.55*s,.749,.787-j*.134),[(0,.087),(-.053,0),(0,-.087),(.053,0)],
                  .011,gold,Z,Y*s)
    box((0,.769,1.004),(.427,.287,.056),ink,.022)
    for s in SIDES:
        box((s*.097,.79,1.042),(.108,.145,.03),chrome,.008)
        box((s*.097,.804,1.067),(.061,.023,.021),pink)
        disk((s*.412,.808,1.002),Z,.084,.091,chrome,16)
        disk((s*.412,.808,1.069),Z,.066,.05,pink if s<0 else cyan,16)
    matrix = Matrix.Translation((0,1.077,0)) @ Matrix.Rotation(.272,4,'X')
    box((0,-.118,0),(1.093,.24,1.992),ink,.033)
    box((0,.007,0),(.979,.026,1.883),violet)
    for s in SIDES:
        box((s*.518,.039,0),(.069,.103,2.056),brass,.026)
        box((s*.554,.092,0),(.016,.055,1.981),pink if s<0 else cyan)
        ramp = [(s*(.429+.045*sin(t*tau)),.075+.307*t*t,.594-1.406*t) for t in [j/24 for j in range(25)]]
        for offset,m in [(0,chrome),(-s*.058,cyan if s>0 else pink)]:
            pipe([(x+offset,y,z) for x,y,z in ramp],.017,m,8)
        for j in [5,11,17,23]:
            x,y,z = ramp[j]
            rod((x,.012,z),(x,y,z),.015,brass)
            rod((x,y,z),(x-s*.058,y,z),.013,gold)
        # Broad tapered bats, with inset enamel and a machined pivot.
        axis = V((-s*.278,0,.161)).normalized()
        root = V((s*.365,.06,.486))
        outline = [(l+.072*cos(a*pi/8),.060*sin(a*pi/8))
                   for l,first in [(0,4),(.318,-4)] for a in range(first,first+9)]
        plate(root,outline,.087,pink,axis,Y.cross(axis))
        plate(root+Y*.052,[(x*.915+.014,z*.79) for x,z in outline],.023,gold,axis,Y.cross(axis))
        disk(root+Y*.067,Y,.035,.022,chrome,16)
        for i in range(4):
            disk((s*.308,.041,.269-i*.12),Y,.039,.033,bulb,10)
    for x,z,mat in [(-.238,-.51,cyan),(.238,-.51,pink),(0,-.112,pink)]:
        turned((x,0,z),Y,[(.153,.013),(.153,.054),(.099,.091),(.094,.159),(.167,.184),
                          (.183,.224),(.168,.269),(.104,.304),(.056,.309)],mat,28)
        ring((x,.043,z),Y,.141,.027,brass,28)
        ring((x,.219,z),Y,.175,.014,gold,28)
        disk((x,.307,z),Y,.075,.024,ink,18,.007)
        disk((x,.32,z),Y,.048,.011,bulb,18)
    for j in range(3):
        for s in SIDES:
            rod((s*.09,.035,.177*j+.085),(0,.035,.177*j+.017),.018,cyan)
    globe((.126,.142,.393),.125,chrome)
    # Glazed side rails keep the sculpted playfield open to the overhead view.
    for s in SIDES:
        box((s*.513,.179,.009),(.008,.189,1.926),glass)
        for z in [-.942,-.178,.546,.953]:
            rod((s*.518,.047,z),(s*.518,.291,z),.023,brass)
        rod((s*.517,.282,-.958),(s*.517,.282,.963),.019,gold)
    box((0,.114,.981),(1.13,.172,.111),chrome,.042)
    matrix = Matrix.Identity(4)
    # Radiating backglass, surrounded by two continuous neon traces.
    for z,w,h,mat in [(-.924,1.286,1.50,ink),(-.831,1.233,1.427,cyan),
                      (-.798,1.176,1.368,violet),(-.771,1.074,1.267,pink),(-.746,1.018,1.211,ink)]:
        box((0,1.827,z),(w,h,.174 if mat==ink and z<-.8 else .051),mat,.147)
    for i in range(16):
        d = X*cos(tau*i/16)+Y*sin(tau*i/16)
        p = V((0,1.946,-.707))
        rod(p+d*.217,p+d*.456,.014,cyan if i%2 else pink)
    for z,r,mat in [(-.682,.41,brass),(-.645,.345,bulb),(-.611,.249,pink)]:
        star((0,1.946,z),r,mat,.042)
    for j in range(-4,5):
        box((j*.097,1.428,-.699),(.058,.097+.088*cos(j*1.3),.038),cyan if j%2 else pink)
    for s in SIDES:
        for i in range(6):
            disk((.639*s,1.426+i*.165,-.924),X,.036,.044,bulb,10)


def kart():
    box((0,.226,0),(.914,.186,1.91),ink,.088)
    for j in SIDES:
        rod((-.796,.282,j*.699),(.796,.282,j*.699),.05,chrome)
        for s in SIDES:
            p = V((s*.66,.281,.699*j))
            axis = X*s
            turned(p,axis,[(.163,-.148),(.241,-.148),(.276,-.112),(.281,-.071),(.281,.071),
                           (.276,.112),(.241,.148),(.163,.148)],rubber,28)
            disk(p+axis*.145,X,.187,.03,chrome,24)
            disk(p+axis*.164,X,.136,.032,leather,24)
            ring(p+axis*.171,X,.198,.029,pink if j<0 else cyan,32)
            for offset in [-.092,-.023,.047,.108]:
                ring(p+axis*offset,X,.276,.0055,ink,32)
            for i in range(5):
                d = Y*sin(tau*i/5)+Z*cos(tau*i/5)
                rod(p+axis*.196,p+axis*.179+d*.131,.019,chrome,6)
            disk(p+axis*.205,X,.062,.068,yellow,8)
    # The nose and impact bumper are lofts with different cross sections.
    skin([[(x,y+h,z) for x,y in rounded(w,d,.069,4)] for z,h,w,d in
          [(.169,.563,.42,.169),(.28,.55,.54,.205),(.54,.479,.61,.217),
           (.857,.331,.641,.202),(1.066,.239,.756,.151)]],yellow)
    for k in range(4):
        for i in range(4):
            z = .396+i*.083
            box(((k-1.5)*.083,.642-(z-.396)*.419,z),(.084,.016,.092),
                ink if (i+k)%2 else chrome,rot=Matrix.Rotation(.4,3,'X'))
    for y,r,mat in [(.153,.085,ink),(.235,.074,yellow),(.214,.026,cyan)]:
        pipe([(x*.079,y,1.113-.183*(x/10)**4+(.069 if mat==cyan else 0)) for x in range(-10,11)],r,mat,10)
    box((0,.409,-.219),(.669,.149,.673),leather,.06)
    tilt = Matrix.Rotation(-.241,3,'X')
    box((0,.732,-.501),(.603,.729,.166),leather,.112,tilt)
    box((0,1.086,-.586),(.452,.219,.187),ink,.069,tilt)
    for s in SIDES:
        pipe([(s*.321,.458,.051),(s*.321,.512,-.339),(s*.31,.767,-.425),
              (s*.256,1.014,-.484),(s*.17,1.141,-.534)],.036,cyan)
        box((.479*s,.339,-.015),(.264,.31,.718),yellow,.084)
        box((.615*s,.31,-.018),(.021,.159,.587),ink)
        for j in range(6):
            box((.631*s,.271+.078*(j%2),-.255+.094*j),(.021,.078,.094),chrome)
        rod((s*.607,.196,-.389),(s*.607,.196,.368),.025,cyan)
        rod((s*.294,.318,-.828),(s*.294,.962,-.939),.043,chrome)
        box((s*.639,.974,-.975),(.048,.184,.343),violet,.018)
        box((s*.658,.973,-.977),(.019,.056,.264),pink,.011)
        for z in [-.954,-.869,-.781]:
            rod((s*.34,.423,z),(s*.611,.32,z),.033,brass)
    box((0,.97,-.964),(1.291,.091,.293),yellow,.037,Matrix.Rotation(-.114,3,'X'))
    box((0,.954,-1.119),(1.257,.046,.035),pink)
    # Steering column, wrapped rim and three brushed aluminium spokes.
    p = V((0,.786,.209))
    axis = V((0,.62,-.785)).normalized()
    rod(p,(0,.372,.445),.044,chrome)
    ring(p,axis,.201,.031,ink,28,8)
    for j in range(3):
        rod(p,p+.20*(X*cos(tau*j/3)+axis.cross(X)*sin(tau*j/3)),.018,chrome)
    disk(p,axis,.063,.078,yellow,10)


def charger():
    for s in SIDES:
        for y,w,mat in [(.055,.53,ink),(.145,.37,brass),(.258,.285,ink)]:
            box((s*1.24,y,0),(w,.116,.68),mat,.046)
        bend = [(s*(.891+.349*cos(j*pi/24)),1.933+.473*sin(j*pi/24),0) for j in range(13)]
        path = [(s*1.24,.195,0),*bend,(s*.623,2.406,0)]
        pipe(path,.111,ink,12)
        pipe([(x,y,z+.103) for x,y,z in path],.041,cyan,10)
        pipe([(x*.954,y*.963,z-.145) for x,y,z in path],.039,brass)
        for j in range(3):
            box((s*1.24,.481+j*.277,.029),(.26,.058,.23),gold,.018)
    box((0,2.385,.014),(1.43,.262,.274),yellow,.051)
    box((0,2.388,.16),(1.211,.165,.046),ink,.026)
    for j in range(4):
        x = (j-1.5)*.248
        ring((x,2.387,.193),Z,.084,.019,brass,18)
        disk((x,2.387,.199),Z,.062,.034,cyan,18,.01)
    box((-1.45,.664,.297),(.368,.975,.419),yellow,.094)
    box((-1.45,.756,.514),(.292,.481,.04),ink,.054)
    plate((-1.45,.76,.551),[(-.053,.102),(.047,.102),(.006,.019),(.065,.019),
                            (-.062,-.142),(-.033,-.032),(-.092,-.032)],.019,cyan)
    pipe([(-1.45,.523,.537),(-1.434,.36,.63),(-1.361,.129,.612),
          (-1.19,.044,.528),(-1.018,.055,.385),(-.987,.287,.27)],.041,rubber,9)


def motorcar():
    box((0,.436,0),(1.77,.288,2.98),ink,.152)
    box((0,.613,-.435),(1.661,.372,1.83),teal,.176)
    box((0,.942,.783),(1.31,.668,1.3),teal,.213)
    box((0,1.263,.764),(.318,.068,1.04),brass,.028)
    for z in [-.899,.965]:
        for s in SIDES:
            p = V((s*.839,.435,z))
            axis = X*s
            turned(p,axis,[(.27,-.139),(.369,-.139),(.422,-.091),(.435,-.04),
                           (.435,.065),(.406,.142),(.364,.159),(.267,.154)],rubber,32)
            ring(p+axis*.151,X,.288,.028,gold,32)
            disk(p+axis*.123,X,.265,.057,ink,24,.015)
            for i in range(9):
                a = tau*i/9
                rod(p+axis*.185,p+axis*.158+(Y*cos(a)+Z*sin(a))*.261,.025,brass,7)
            disk(p+axis*.187,X,.098,.076,brass,18,.018)
            fender = [p+Y*(.54*sin(i*pi/18))+Z*(.548*cos(i*pi/18)) for i in range(19)]
            pipe(fender,.137,teal,12)
            pipe([pt+axis*.104 for pt in fender],.028,gold,8)
    for s in SIDES:
        box((s*.862,.689,-.036),(.209,.204,.822),teal,.06)
        box((s*.896,.789,-.036),(.217,.041,.747),brass,.018)
        ring((s*.883,.966,-.053),X,.094,.015,gold,20)
        for j in range(5):
            rod((s*.649,.844,.618+j*.116),(s*.69,1.024,.618+j*.116),.017,gold)
        lamp = V((s*.702,1.037,1.207))
        disk(lamp,Z,.216,.25,brass,24,.044)
        ring(lamp+Z*.141,Z,.179,.026,gold,26)
        disk(lamp+Z*.133,Z,.16,.081,bulb,26,.025)
    box((0,.881,1.451),(.932,.502,.119),brass,.112)
    box((0,.882,1.519),(.837,.421,.081),ink,.101)
    for j in range(5):
        y = .734+j*.073
        rod((-.342,y,1.566),(.342,y,1.566),.024,gold)
    pipe([(.096*j,.559,1.615-.077*(j/9)**4) for j in range(-9,10)],.056,brass,10)
    box((0,.945,-.547),(1.213,.143,.677),wood,.068)
    tilt = Matrix.Rotation(-.247,3,'X')
    box((0,1.184,-.931),(1.29,.64,.23),wood,.113,tilt)
    for j in range(8):
        x = (j-3.5)*.148
        box((x,1.197,-.818),(.181,.568,.125),wood,.057,tilt)
    pipe([(-.657,.997,-.868),(-.654,1.421,-.993),(-.536,1.533,-1.016),
          (.536,1.533,-1.016),(.654,1.421,-.993),(.657,.997,-.868)],.025,brass)
    hub = V((-.28,1.305,.092))
    axis = V((0,.74,.67)).normalized()
    rod(hub,(-.28,.71,.491),.047,brass)
    ring(hub,axis,.263,.034,wood,28,8)
    for j in range(3):
        d = X*cos(tau*j/3)+axis.cross(X)*sin(tau*j/3)
        rod(hub,hub+d*.241,.023,brass)
    disk(hub,axis,.081,.065,brass,14)
    # Dense sweeping drum beneath the nose, with individual staggered tufts.
    drum_center = V((0,.295,1.578))
    disk(drum_center,X,.239,1.604,bristles,32)
    for s in SIDES:
        disk(drum_center+X*s*.804,X,.174,.085,brass,20,.023)
    for i in range(37):
        x = (i-18)*.0433
        for j in range(11):
            a = j*tau/11+i*.274
            d = Y*cos(a)+Z*sin(a)
            p = drum_center+X*x+d*.227
            rod(p,p+d*(.04+.025*sin(i*1.63+j))+X*.024,.018,bristles if j%3 else rubber,5)


def miniature_house(p, w, d, h, roofing, clock=False):
    x,y,z = p
    box((x,y+h*.42,z),(w,h*.84,d),linen,.021)
    roof_shape = [(-w*.58,h*.82),(w*.58,h*.82),(w*.52,h*.88),(0,h*1.34),(-w*.52,h*.88)]
    plate((x,y,z),roof_shape,d*1.16,roofing)
    for j in (-1,0,1):
        wx = x+j*w*.314
        arch(wx,y+h*.174,z+d*.507,w*.216,h*.346,h*.141,wood,.018)
        arch(wx,y+h*.192,z+d*.527,w*.158,h*.318,h*.12,light,.016)
        box((wx,y+h*.38,z+d*.555),(.009,h*.382,.009),wood)
    for s in SIDES:
        for j in range(4):
            f = j/4
            rod((x+s*w*.52*(1-f),y+h*(.887+.46*f),z-d*.585),
                (x+s*w*.52*(1-f),y+h*(.887+.46*f),z+d*.585),.009,brass if j==0 else roofing)
    if clock:
        box((x,y+h*1.32,z),(w*.39,h*.74,d*.61),linen,.02)
        disk((x,y+h*1.78,z),Y,w*.268,h*.39,roofing,4,bevel=.02)
        q = V((x,y+h*1.464,z+d*.32))
        disk(q,Z,w*.159,.025,brass,20)
        disk(q+Z*.016,Z,w*.126,.014,bulb,20)
        rod(q+Z*.026,q+Z*.026+Y*h*.152,.008,ink)
        rod(q+Z*.027,q+Z*.027+X*w*.085+Y*h*.039,.008,ink)


def diorama():
    box((0,.419,0),(3.49,.824,2.47),wood,.158)
    for y,w,d,mat in [(.067,3.55,2.54,brass),(.764,3.54,2.52,brass),(.829,3.58,2.56,gold),
                       (.88,3.48,2.46,moor)]:
        box((0,y,0),(w,.056,d),mat,.123)
    for s in SIDES:
        for i in range(4):
            x = (i-1.5)*.772
            box((x,.413,s*1.228),(.685,.426,.084),brass,.06)
            box((x,.414,s*1.273),(.62,.352,.028),teal,.054)
    # Keep the original 1.36 m by 0.68 m running loop and rail elevation.
    for j in range(72):
        a = j*tau/72
        p = V((1.36*cos(a),.901,-.155+.68*sin(a)))
        tangent = V((-1.36*sin(a),0,.68*cos(a))).normalized()
        rod(p-Y.cross(tangent)*.104,p+Y.cross(tangent)*.104,.018,wood,5)
    for s in SIDES:
        pipe([((1.36+s*.061)*cos(j*tau/100),.921,-.155+(.68+s*.061)*sin(j*tau/100))
              for j in range(101)],.01,gold)
        pipe([(s*(.033+.96*j/24),.918+s*.001,-.42+.5*sin(j*pi/48))
              for j in range(25)],.009,brass)
    # A hillside station and two foreground villages frame the train's loop.
    miniature_house((-.49,.916,-.167),.63,.33,.49,slate,True)
    miniature_house((.49,.916,-.139),.53,.29,.343,wine)
    miniature_house((.97,.916,.04),.229,.193,.212,teal)
    for i in range(14):
        a = i*tau/14
        x,z = 1.52*cos(a),-.155+.9*sin(a)
        if z>.622:
            continue
        h = .16+.156*sin(a*7)**2
        for j in range(3):
            turned((x,.91+j*h*.17,z),Y,[(h*(.29-j*.06),0),(.026,h*.53),(.009,h*.61)],fir,10)
    # Stone viaduct in relief behind the live track. Apertures are open.
    for i in range(5):
        x = (i-2)*.275
        box((x-.134,.997,-.958),(.063,.174,.146),granite,.012)
        for j in range(9):
            a,b = j*pi/9,(j+1)*pi/9
            outline = [(r*cos(t),r*sin(t)) for r,t in
                       [(.11,a),(.157,a),(.157,b),(.11,b)]]
            plate((x,1.037,-.958),outline,.142,granite)
    box((0,1.2,-.958),(1.47,.071,.194),slate,.021)
    for s in SIDES:
        lamp = (s*1.47,.91,.676)
        table_lamp(*lamp,.76)
    # The three levers sit inside the real interaction footprint.
    desk = Matrix.Rotation(.176,3,'X')
    box((0,.954,1.011),(2.16,.169,.487),wood,.084,desk)
    box((0,1.035,1.02),(2.14,.042,.475),brass,.08,desk)
    box((0,1.059,1.018),(2.058,.028,.402),wood,.074,desk)
    for i,mat in enumerate((wine,teal,brass)):
        x = (i-1)*.628
        box((x,1.089,1.034),(.402,.05,.302),ink,.042,desk)
        disk((x,1.129,.983),X,.108,.167,brass,20,.023)
        disk((x,1.13,.983),X,.077,.178,ink,18,.018)
        rod((x,1.14,.985),(x,1.264,1.064),.034,gold,12)
        globe((x,1.275,1.067),.061,mat)


def alps():
    rock = [material("Blue shale "+str(i), c, .07,.86,.23) for i,c in enumerate(
        ["10192f","17243e","1b2947","253459","2a3b60","344971"])]
    snow = [material("Moonlit snow "+str(i), c, .06,.8,.27) for i,c in enumerate(
        ["3c5278","4a608a","596e96","7185ab","889cbe","a0aec8"])]
    # Sculpt connected ridgelines and ravines with cross-sections across each
    # range. The separated ridges give genuine parallax from the causeway.
    count = 256
    for layer,(radius,height,width) in enumerate([(73,22,17),(60,15,14),(47,7,11)]):
        rings = []
        for j in range(9):
            t = j/8
            strip = []
            for i in range(count):
                a = i*tau/count
                ridge = .48+.238*cos(7*a+layer)+.137*sin(13*a+layer*1.6)+.083*cos(23*a-layer)
                ridge += .054*sin(39*a)+.031*cos(61*a+layer)
                crest = -5+height*(.38+ridge)
                fold = 2.9*sin(11*a+layer)+1.53*cos(19*a+2*t)+.72*cos(51*a+4*t)
                r = radius+(t-.5)*width*2+fold*(.46+.4*sin(t*pi))
                h = -13.2+(crest+13.2)*sin(pi*t)**1.15
                h += sin(pi*t)*(1.18*sin(47*a+t*9.5)+.53*cos(79*a-t*8))
                strip.append(V((r*cos(a),h,r*sin(a))))
            rings.append(strip)
        for j in range(8):
            for i in range(count):
                k = (i+1)%count
                a,b,c,d = rings[j][i],rings[j+1][i],rings[j+1][k],rings[j][k]
                for face in [(a,d,b),(d,c,b)]:
                    u,v,w = face
                    normal = (v-u).cross(w-u).normalized()
                    # Wind strips the crests and exposes dark faces in the gullies.
                    frost = (u.y+v.y+w.y)/3 + 5.1*normal.y + 1.8*sin(i*.337+j*.751)
                    shade = max(0,min(5,round(2.5+2.8*normal.dot(V((-.58,.59,.55)))+
                                             .77*sin(i*2.59+j*4.3))))
                    palette = snow if frost>7.2-layer*2.7 else rock
                    surface(face,[(0,1,2)],palette[shade])


def export(build, stem):
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for array in (vertices, faces, finishes, smooth):
        array.clear()
    build()
    mesh = bpy.data.meshes.new(stem)
    mesh.from_pydata(vertices, [], faces)
    slots = list(dict.fromkeys(finishes))
    for mat in slots:
        mesh.materials.append(mat)
    for f,mat,soft in zip(mesh.polygons,finishes,smooth):
        f.material_index = slots.index(mat)
        f.use_smooth = soft
    assert not mesh.validate(verbose=True), stem
    mesh.update()
    obj = bpy.data.objects.new(stem, mesh)
    bpy.context.collection.objects.link(obj)
    path = OUT / (stem + ".glb")
    result = bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_yup=True,
        export_materials='EXPORT', export_normals=True, export_texcoords=False,
        export_animations=False, export_cameras=False, export_lights=False)
    assert 'FINISHED' in result
    print(stem, len(mesh.loop_triangles), "triangles", len(slots), "materials", path.stat().st_size, "bytes")


targets = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
for kind, builders in [("express", [locomotive,pullman,kiosk,motorcar,diorama,alps]),
                       ("neon", [stage_mic,pinball,kart,charger])]:
    for builder in builders:
        stem = kind + "_" + builder.__name__
        if not targets or stem in targets:
            export(builder, stem)
