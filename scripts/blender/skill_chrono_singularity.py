"""Build and round-trip the Chrono Singularity in Blender 5.3 background mode."""
from pathlib import Path
from math import sin, cos, tau, pi
import sys
import bpy
from mathutils import Vector

# Reuse the kit's procedural material and validation code without creating a cache
# in the project when this script runs under Blender's embedded Python.
sys.path.insert(0, str(Path(__file__).resolve().parent))
cache = sys.dont_write_bytecode
try:
    sys.dont_write_bytecode = True
    from skill_solar_guillotine import (BULLION, SATIN, export_and_check, finish,
                                        prepare_mesh, surface_maps)
finally:
    sys.dont_write_bytecode = cache
    sys.path.pop(0)

OUT = Path(__file__).resolve().parents[2] / "assets/props/skills/skill_chrono_singularity.glb"
OUT.parent.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
maps = surface_maps('Chrono')
palette = [
    finish(maps, 'Champagne gold', BULLION, 'Brushed', .045),
    finish(maps, 'Satin antique brass', SATIN, 'Brushed', .025),
    finish(maps, 'Eclipse glass', (.005,.003,.017), 'Peened'),
    finish(maps, 'Midnight enamel', (.029,.014,.073), 'Peened'),
    finish(maps, 'Ion opal', (.002,.73,1), 'Prism', 4.65),
    finish(maps, 'Amethyst', (.31,.006,1), 'Prism', 4.15),
    finish(maps, 'Tourmaline', (1,.008,.24), 'Prism', 3.85)]
gold, brass, black, ink, cyan, violet, pink = range(len(palette))
verts, faces, indices, names = [], [], [], []


def polar(a, r, z=0, tangent=0):
    return Vector((r*cos(a)-tangent*sin(a), r*sin(a)+tangent*cos(a), z))


def face(ids, mat):
    faces.append(ids)
    indices.append(mat)


def loft(rows, mat, closed=False):
    n, m, base = len(rows[0]), len(rows), len(verts)
    for row in rows:
        verts.extend(row)
    for j in range(m if closed else m-1):
        a, b = base+j*n, base+(j+1)%m*n
        for k in range(n):
            l = (k+1)%n
            face((a+k, a+l, b+l, b+k), mat)
    if not closed:
        face(tuple(reversed(range(base, base+n))), mat)
        face(tuple(range(base+(m-1)*n, base+m*n)), mat)


def ring(r, w, h, mat, z=0, n=128, center=Vector()):
    b = min(w, h)*.35
    profile = [(w-b,h), (w,h-b), (w,b-h), (w-b,-h),
               (b-w,-h), (-w,b-h), (-w,h-b), (b-w,h)]
    loft([[center+polar(tau*i/n, r+x, z+y) for x,y in profile]
          for i in range(n)], mat, True)


def gem(center, r, h, mat, n=12):
    loft([[center+polar(tau*i/n, r*s, h*z) for i in range(n)]
          for s,z in [(.24,-1), (1,-.13), (1,.12), (.47,1)]], mat)


def rod(a, b, w, mat, n=8):
    axis = (b-a).normalized()
    u = axis.orthogonal().normalized()*w
    v = axis.cross(u)
    loft([[p+u*cos(i*tau/n)+v*sin(i*tau/n) for i in range(n)] for p in (a,b)], mat)


def relief(a, outline, z, h, mat, center=Vector(), bevel=.09):
    # Chamfer both faces of a convex relief.
    x0, y0 = [sum(c)/len(c) for c in zip(*outline)]
    loft([[center+polar(a, x+(x0-x)*s, z+h*t, y+(y0-y)*s) for x,y in outline]
          for s,t in [(bevel,-1), (0,-.72), (0,.72), (bevel,1)]], mat)


def gear(center, r, depth, count):
    ring(r*.91, r*.09, depth, brass, n=count*2, center=center)
    for i in range(count):
        w = r*pi/count
        relief(tau*i/count, [(r*.967,-w*.64), (r*1.051,-w*.53),
                              (r*1.09,-w*.36), (r*1.09,w*.36),
                              (r*1.051,w*.53), (r*.967,w*.64)], 0, depth*.91, gold, center)


def hairspring(center, radius, turns, mat):
    # A continuous rectangular strip, wound outwards to the outer stud.
    rows = []
    for j in range(32*turns+1):
        t = j/(32*turns)
        rows.append([center+polar(tau*t*turns, radius*(.19+.81*t+dr), dz)
                     for dr,dz in [(-.024,-.006),(.024,-.006),(.024,.006),(-.024,.006)]])
    loft(rows, mat)


def planets(radius, height, phase):
    # A second train of open pinions with three polished spokes and ruby pivots.
    for i in range(6):
        a = phase+i*tau/6
        c = polar(a,radius,height)
        gear(c,.103,.019,8)
        for j in range(3):
            rod(c,c+polar(a+j*tau/3,.091),.011,gold,4)
        gem(c,.034,.033,pink,10)
        ring(.037,.006,.008,gold,.019,12,c)


def commit(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    for material in palette:
        mesh.materials.append(material)
    for p, index in zip(mesh.polygons, indices):
        p.material_index = index
    prepare_mesh(mesh, cyan)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    names.append(name)
    for buf in (verts, faces, indices):
        buf.clear()
    return obj


# A continuous double helix of fluted meridians over a polished eclipse.
loft([[polar(tau*i/128, .72*cos(b), .72*sin(b)) for i in range(128)]
      for b in [(j/64-.5)*(pi-.024) for j in range(65)]], black)
for i in range(6):
    for r,w,mat in [(.725,.036,brass), (.732,.012,violet), (.731,.006,gold)]:
        rows = []
        for j in range(49):
            b = (j/48-.5)*2.83
            a = tau*i/6+.79*sin(b)
            rows.append([polar(a, (r+d)*cos(b), (r+d)*sin(b),
                               t*cos(b)**.65+(.022 if mat == gold else 0)*cos(b))
                         for d,t in [(-.009,-w), (.009,-w), (.009,w), (-.009,w)]])
        loft(rows, mat)
for side in (-1,1):
    gem(Vector((0,0,.716*side)), .127, .046, gold, 16)
    gem(Vector((0,0,.756*side)), .069, .036, cyan)
    # Concentric astronomical scales at both poles.
    ring(.194,.017,.013,brass,.698*side,80)
    ring(.152,.006,.008,cyan,.713*side,64)
    for j in range(24):
        a = j*tau/24
        rod(polar(a,.137,.713*side),polar(a,.214 if j%3==0 else .176,.708*side),
            .007,gold,6)
# The gilded equatorial seam is interrupted by six cabochons.
ring(.72,.016,.021,brass)
for j in range(6):
    a = (j+.5)*tau/6
    c = polar(a,.728)
    for radius, depth, mat in [(.083,0,brass),(.062,.021,gold),(.049,.034,violet)]:
        loft([[c+polar(a,depth+z,scale*radius*sin(tau*k/12),scale*radius*cos(tau*k/12))
               for k in range(12)] for scale,z in [(.88,-.018),(1,0),(.84,.013),(.5,.021)]],mat)
commit("EventHorizonCore")

ring(1.325,.035,.044,brass)
ring(1.36,.009,.018,cyan)
for i in range(24):
    a = tau*i/24
    for offset, width, mat in [(0,.087,ink), (.059,.017,gold), (-.026,.036,cyan if i%2 else violet)]:
        rows = []
        for j in range(17):
            t = j/16
            z = .12*sin(3.8*t) + (.009 if mat != ink else 0)
            h = .034 if mat == ink else .032
            rows.append([polar(a+.42*t*t+(offset+s*width)*(.18+.82*t),
                               .851+.48*t, z+h*d) for s,d in [(-1,-1),(1,-1),(1,1),(-1,1)]])
        loft(rows,mat)
commit("AccretionRingInner")

ring(2.35,.048,.046,ink,n=112)
for side in (-1,1):
    ring(2.35+side*.043,.013,.023,gold,n=112)
    ring(2.35,.014,.012,pink,side*.05,n=112)
for i in range(24):
    a = tau*i/24
    for j,mat in enumerate((brass,gold,pink)):
        for s in (-1,1):
            y = .155-j*.095
            relief(a, [(2.34+s*.002,y), (2.34+s*.134,y-.114), (2.34+s*.12,y-.158),
                       (2.34+s*.002,y-.048)], .068+j*.002,.018,mat)
    b = a+pi/24
    c = polar(b,2.35,.054)
    gem(c,.063,.048,brass)
    gem(c+Vector((0,0,.04)),.038,.04,cyan,8)
commit("AccretionRingOuter")

gear(Vector(),1.55,.064,36)
ring(1.43,.018,.014,gold,.068)
ring(1.26,.018,.032,gold)
for i,label in enumerate("XII I II III IV V VI VII VIII IX X XI".split()):
    a = pi/2-i*tau/12
    for s in (-1,1):
        rod(polar(a,1.325),polar(a+s*.245,1.16),.023,brass)
        rod(polar(a+s*.245,1.16),polar(a+s*.17,1.33),.014,gold)
    for w,h,z,mat in [(.181,.119,.081,gold),(.161,.099,.109,ink)]:
        outline = [(1.387+x*h,y*w) for x,y in
                   [(-1,-.74),(-.66,-1),(.66,-1),(1,-.74),(1,.74),(.66,1),(-.66,1),(-1,.74)]]
        relief(a,outline,z,.024,mat)
    for k,letter in enumerate(label):
        # Positive tangent points left at XII when viewed from above.
        x = ((len(label)-1)/2-k)*.054
        for sign in ([0] if letter == "I" else [-1,1]):
            foot = x+(.022*sign if letter=="X" else 0)
            head = x-.022*sign
            relief(a,[(1.322,foot-.009),(1.322,foot+.009),(1.452,head+.009),
                      (1.452,head-.009)],.141,.012,gold)
        for y in (1.322,1.452):
            rod(polar(a,y,.143,x-.022),polar(a,y,.143,x+.022),.008,gold,4)
    for sign in (-1,1):
        gem(polar(a,1.387,.136,sign*.14),.012,.009,gold,8)
# Sixty minute graduations, with raised opal indices at each hour.
for i in range(60):
    a = i*tau/60
    rod(polar(a,1.511,.07),polar(a,1.597 if i%5==0 else 1.553,.07),
        .011 if i%5==0 else .007, cyan if i%5==0 else gold,6)
planets(1.525,.079,pi/12)
commit("ClockworkCageA")

for s in (-1,1):
    ring(2.05+s*.063,.031,.038,gold)
ring(2.05,.018,.022,cyan)
for i in range(32):
    a = i*tau/32
    gem(polar(a,2.05),.108 if i%4==0 else .082,.063,brass,6)
    if i%4==0:
        gem(polar(a,2.05,.054),.081,.097,cyan,6)
    if i%16==0:
        for s in (-1,1):
            relief(a,[(2.05+s*.012,-.114),(2.05+s*.394,0),(2.05+s*.012,.114)],0,.043,gold)
            relief(a,[(2.05+s*.012,-.067),(2.05+s*.304,0),(2.05+s*.012,.067)],.049,.018,cyan)
# Paired pallet stones and an open balance cock at each quarter.
for i in range(4):
    a = i*pi/2+pi/4
    c = polar(a,1.846,.046)
    ring(.172,.014,.023,gold,0,40,c)
    hairspring(c,.147,4,brass)
    gem(c,.039,.047,pink)
    for s in (-1,1):
        knee = polar(a,1.918,.075,s*.158)
        rod(c,knee,.011,gold)
        rod(knee,polar(a,2.07,.047,s*.23),.015,brass)
        gem(knee,.031,.033,violet,8)
planets(2.122,.073,pi/8)
commit("ClockworkCageB")

for s in (-1,1):
    ring(2.65,.044,.032,brass,.105*s)
    ring(2.695,.011,.016,gold,.105*s)
    loft([[polar(a,2.65+.16*sin(6*a)**2+t,.105*s+d) for d,t in
           [(-.021,-.024),(.021,-.024),(.021,.024),(-.021,.024)]]
          for a in [tau*j/144 for j in range(144)]],gold,True)
for i in range(12):
    a = i*tau/12
    gem(polar(a,2.65),.119,.184,gold)
    gem(polar(a,2.65,.157),.067,.074,violet)
    for j in (-1,0,1):
        relief(a+j*.037,[(2.7,-.053),(2.82,-.046),(3.13-.16*abs(j),0),(2.82,.046),(2.7,.053)],
               0,.049,gold if not j else brass)
    if i%2==0:
        for s in (-1,1):
            c = polar(a+pi/12+s*.067,2.624,.172)
            gear(c,.17,.031,12)
            gem(c,.067,.058,cyan if s==1 else violet)
            ring(.066,.009,.011,gold,.027,16,c)
            for k in range(5):
                rod(c,c+polar(k*tau/5,.146),.017,gold,5)
planets(2.575,.151,pi/12)
commit("ClockworkCageC")

# Both hands point to XII at rest. The split spear frames the inset hour hand.
for length,w,z,mat in [(1.685,.145,.826,cyan),(1.09,.088,.902,violet)]:
    for s in (-1,1):
        relief(pi/2,[(-.28,s*.001),(.68*length,s*w),(length,s*.001),(.68*length,s*(w-.046))],
               z,.027,gold,bevel=.025)
        # Pierced lancets leave the dial visible through each hand.
        for t in (.39,.56,.79):
            start = Vector((0,t*length-.072,z+.026))
            knee = Vector((s*w*.53,t*length,z+.026))
            end = Vector((0,t*length+.072,z+.026))
            rod(start,knee,.011,brass,5)
            rod(knee,end,.011,gold,5)
    gem(Vector((0,-.277,z)),.079,.048,mat)
    gem(Vector((0,.68*length,z)),w*.46,.041,mat)
gem(Vector((0,0,.858)),.196,.12,brass,16)
ring(.139,.024,.018,gold,.951,n=32)
gem(Vector((0,0,.976)),.107,.086,cyan)
ring(.181,.012,.011,brass,.921,64)
hairspring(Vector((0,-.278,.965)),.103,3,gold)
ring(.112,.01,.013,brass,.965,48,Vector((0,-.278,0)))
gem(Vector((0,-.278,.968)),.038,.03,pink)
for j in range(12):
    gem(polar(tau*j/12,.139,.977),.016,.016,gold if j%3 else violet,8)
commit("PendulumNeedles")

# Twisted double-ended opal in an open lantern with amethyst satellites.
loft([[polar(tau*i/16+twist,r,z) for i in range(16)] for z,r,twist in
      [(-.39,.045,0),(-.22,.136,.14),(-.16,.151,.19),(0,.166,0),(.16,.151,-.19),(.22,.136,-.14),(.39,.045,0)]],cyan)
for i in range(4):
    gem(polar(tau*i/4,.179),.06,.254,violet,10)
for s in (-1,1):
    ring(.206,.016,.014,gold,.246*s,n=48)
for s in (-1,1):
    for z,r,h,mat in [(.38,.239,.133,black),(.453,.249,.041,gold),(.519,.183,.045,brass),
                      (.568,.139,.027,gold),(.635,.093,.065,violet)]:
        gem(Vector((0,0,z*s)),r,h,mat,16)
for i in range(4):
    a = tau*i/4+pi/4
    rod(polar(a,.213,-.401),polar(a,.213,.401),.048,ink)
    rod(polar(a,.251,-.404),polar(a,.251,.404),.019,gold)
# Chased end caps with flutes, double gold collets and a twisted wire cage.
for sign in (-1,1):
    for z,r,w,mat in [(.316,.187,.012,brass),(.395,.228,.013,gold),
                      (.512,.173,.011,ink),(.599,.081,.009,gold)]:
        ring(r,w,.012,mat,z*sign,32)
    for j in range(12):
        a = j*tau/12
        rod(polar(a,.232,.457*sign),polar(a,.103,.586*sign),.012,gold,8)
        gem(polar(a,.231,.42*sign),.019,.024,pink if j%3==0 else brass,8)
    for j in range(4):
        a = j*pi/2
        for s in (-1,1):
            loft([[polar(a+s*t*pi/4,.209+dr,sign*(.247-.247*t)+dz)
                   for dr,dz in [(-.008,-.007),(.008,-.007),(.008,.007),(-.008,.007)]]
                  for t in [k/10 for k in range(11)]],gold)
pylon = commit("GravityPylon0")
for i in range(1,6):
    copy = pylon.copy()
    copy.name = f"GravityPylon{i}"
    bpy.context.collection.objects.link(copy)
    names.append(copy.name)

export_and_check(OUT, names, 211_376)
