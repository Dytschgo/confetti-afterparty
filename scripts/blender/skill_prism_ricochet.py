"""Blender 5.3 -b --factory-startup -P scripts/blender/skill_prism_ricochet.py

Author in Godot space, Y up. Every moving assembly shares the world origin.
"""
from math import cos, sin, pi, tau
from pathlib import Path
import sys
from mathutils import Vector, Matrix

# Load the adjacent builder without leaving a __pycache__ in the project.
sys.path.insert(0, str(Path(__file__).resolve().parent))
old_flag = sys.dont_write_bytecode
try:
    sys.dont_write_bytecode = True
    from skill_typhoon_drones import (surfaces, finish, shell, turn, ring, disc,
        tube, bezier, seal, export, verts, faces, slots, uvs, chart)
finally:
    sys.dont_write_bytecode = old_flag
    sys.path.pop(0)

up = Matrix(((1,0,0),(0,0,1),(0,-1,0)))  # Exact axis swap keeps the soles at Y=0.


def polar(a, r, y, side=0):
    return Vector((r*cos(a)+side*sin(a),y,-r*sin(a)+side*cos(a)))


def radial(a):
    return Matrix.Rotation(a+pi/2,3,'Y')


def hoop(y,r,w,m,n=96):
    ring(r,y,w,m,rot=up,n=n)


def pedestal():
    # Rolled lips on the stepped octagon, then an undercut circular socket.
    for y,h,r,m in [(0,.052,.55,obsidian),(.052,.014,.55,gold),(.066,.032,.529,brass),
                    (.098,.059,.487,navy),(.157,.013,.472,ice),(.17,.041,.446,brass)]:
        b = min(.008,h*.23)
        turn([(r-.012,y),(r-.004,y+b*.4),(r,y+b),(r,y+h-b),
              (r-.004,y+h-b*.4),(r-.012,y+h)],m,rot=up,n=8,repeat=(8,1))
    turn([(.322,.205),(.322,.216),(.309,.227),(.276,.237),(.252,.254),(.239,.284),
          (.224,.308),(.202,.316),(.192,.344),(.15,.349)],obsidian,rot=up,n=96,repeat=(6,1))
    for y,r,m,w in [(.215,.391,gold,.009),(.222,.31,brass,.012),(.246,.266,ice,.006),
                    (.291,.234,brass,.012),(.308,.216,amber,.006),(.343,.175,gold,.012)]:
        hoop(y,r,w,m)
    for i in range(8):
        a = i*tau/8
        def p(r,y,s=0):
            return polar(a,r,y,s)
        # Broad flat soles, curved knuckles and split gold talons.
        rows = []
        for y,d,w,l in [(0,.534,.063,.063),(.006,.534,.072,.07),(.019,.534,.073,.07),
                        (.031,.533,.071,.066),(.047,.528,.062,.06),(.065,.52,.049,.052),
                        (.094,.506,.046,.047),(.123,.492,.05,.045),(.151,.475,.061,.046),
                        (.18,.45,.066,.044),(.203,.429,.056,.042),(.219,.402,.038,.025)]:
            rows.append([p(d+l*cos(j*tau/16),y,w*sin(j*tau/16)) for j in range(16)])
        shell(rows,brass)
        for side in (-1,0,1):
            tube(bezier([p(.585,.012,.034*side),p(.627,.082,.031*side),
                         p(.49,.095,.014*side),p(.473,.183,.019*side)]),.008,gold,10)
        disc(.028,.538,.007,bronze,p(0,.13),radial(a),20)
        disc(.018,.546,.006,rose if i%2 else ice,p(0,.13),radial(a),10)
        # Recessed channels between the cast feet. Fine luminous traces sit
        # inside the wider dark rails, with a via at each junction.
        for s in (-1,1):
            path = [p(.305,.212,s*.027),p(.345,.212,s*.027),p(.366,.212,s*.051),p(.398,.212,s*.051)]
            tube(path,.009,obsidian)
            tube([q+Vector((0,.006,0)) for q in path],.004,ice)
        mid = a+pi/8
        for h in (.114,.142):
            tube([polar(mid,.451,h,d) for d in (-.126,.126)],.004,gold)
        for d in (-.11,0,.11):
            disc(.009,.451,.006,gold,polar(mid,0,.128,d),radial(mid),12)
    seal("GroundPedestal",True)


def frame():
    for y,r,m,t in [(.38,.17,brass,.022),(.408,.181,ice,.006),(.435,.19,gold,.013),
                    (1.565,.19,gold,.013),(1.6,.18,ice,.006),(1.628,.162,brass,.023),
                    (1.66,.139,gold,.01)]:
        hoop(y,r,t,m,80)
    for i in range(4):
        a = i*pi/2
        def p(d,y,s=0):
            return polar(a,d,y,s)
        # Repeated lancets tied by tension rods. Keep the orbit of the
        # turning focus dial clear at the equator.
        for s in (-1,1):
            def q(r,h,side=0):
                return p(r,1+s*h,side)
            rail = (bezier([q(.147,.647),q(.278,.605),q(.427,.555),q(.446,.377)],18)
                    + bezier([q(.446,.377),q(.452,.312),q(.433,.194),q(.389,.121)],12)[1:])
            tube(rail,.023,brass,12)
            for side in (-1,1):
                offset = p(0,0,side*.028)
                tube([v+offset for v in rail],.006,gold)
                # Scrolls curl inwards under the cathedral arch.
                scroll = []
                for j in range(32):
                    t = j/31
                    theta = -pi*.51 + tau*1.22*t
                    r = .086*(1-.86*t)
                    scroll.append(q(.387+r*cos(theta),.419+r*sin(theta),side*.028))
                tube(scroll,.0067,gold)
                disc(.013,0,.011,amber,scroll[-1],up,12)
            tube([q(.404,.149),q(.404,.361),q(.373,.47)],.009,bronze,10)
            tube([q(.464,.243),q(.471,.31),q(.468,.38)],.008,amber,10)
            for j in range(3,29,4):
                disc(.010,0,.006,gold,rail[j]+p(.021,0),radial(a),10)
            for h in (.19,.22,.385):
                disc(.032,0,.008,gold,q(.442 if h>.25 else .424,h),up,20)
        tube([p(.39,.865),p(.374,1),p(.39,1.135)],.014,bronze,12)
        for j in range(3):
            d = .398+j*.041
            top = .59-j*.074
            turn([(.042,.173),(.046,.203),(.044,.232),(.033,.255),(.03,top-.046),
                  (.036,top-.028),(.035,top),(.022,top+.018)],brass if j!=1 else bronze,p(d,0),up,16)
            for y in (.248,top-.032):
                disc(.037,y,.007,gold,p(d,0),up,16)
        # Jewel-set finials rise above each shoulder of the cage.
        foot = p(.423,0)
        turn([(.028,1.402),(.035,1.461),(.044,1.48),(.045,1.501),(.032,1.52),
              (.021,1.54),(.014,1.618),(.004,1.674)],brass,foot,up,24)
        ring(.043,1.497,.006,gold,foot,up,24)
        turn([(.013,1.508),(.034,1.552),(.031,1.562),(.009,1.609)],rose if i%2 else ice,foot,up,8)
        for side in (-1,1):
            tube(bezier([p(.426,1.49,side*.036),p(.456,1.554,side*.047),
                         p(.415,1.576,side*.024),p(.423,1.653)]),.005,gold)
    seal("BrassFrame",True)


def focus():
    turn([(.479,.957),(.487,.941),(.507,.932),(.578,.932),(.591,.94),(.6,.956),
          (.6,1.044),(.591,1.06),(.578,1.068),(.507,1.068),(.487,1.059),(.479,1.043)],
         navy,rot=up,n=144,loop=True,repeat=(12,1))
    for y,r,m,t in [(.935,.569,brass,.014),(1.065,.569,brass,.014),(.95,.598,gold,.006),
                    (1.05,.598,gold,.006),(1,.602,amber,.004),(.94,.49,bronze,.009),
                    (1.06,.49,gold,.009),(1.069,.514,ice,.004),(.931,.514,rose,.004)]:
        hoop(y,r,t,m,112)
    for j in range(360):
        a = j*tau/360
        major = j%10==0
        h = .035 if major else (.024 if j%5==0 else .013)
        w = .0028 if major else .00165
        # Inset scale bounded by polished lips, with a second radial dial.
        rows = [[polar(a,d,y,s) for d,s in [(.599,-w),(.602,-w),(.603,-w*.5),
                 (.603,w*.5),(.602,w),(.599,w)]] for y in (1.041-h,1.041)]
        shell(rows,gold if major else silver)
        if j%5==0:
            tube([polar(a,r,1.068) for r in (.524 if major else .535,.555)],.0025,gold,6)
    for i in range(8):
        a = i*tau/8
        p,rot = Vector((0,1,0)),radial(a)
        turn([(.056,.497),(.074,.513),(.086,.545),(.086,.593),(.079,.61),
              (.074,.619),(.062,.625)],brass,p,rot,32)
        disc(.061,.624,.006,obsidian,p,rot,32)
        for r,z,w,m in [(.084,.579,.007,gold),(.067,.621,.005,gold),(.047,.631,.005,ice)]:
            ring(r,z,w,m,p,rot,36)
        turn([(.042,.629),(.04,.635),(.03,.644),(.016,.648)],rose if i%2 else ice,p,rot,24)
        for j in range(6):
            pt = p+rot@Vector((.056*cos(tau*j/6),.056*sin(tau*j/6),0))
            disc(.004,.631,.002,gold,pt,rot,8)
        for sign in (-1,1):
            path = [polar(a+tau*t/8,.601,1+sign*(.018+.01*sin(tau*t)))
                    for t in (j/18 for j in range(2,17))]
            tube(path,.0037,ice if i%2 else rose)
    seal("FocusRing",True)


def crystal():
    def facet(ids,m,bevel=False):
        a,b,c = [verts[i] for i in ids]
        normal = (b-a).cross(c-a).normalized()
        axis = max(range(3),key=lambda i:abs(normal[i]))
        faces.append(ids)
        slots.append(m)
        uvs.extend(tuple(2*p[j] for j in range(3) if j!=axis) for p in (a,b,c))
        if not bevel:
            chart([tuple(p[j] for j in range(3) if j!=axis) for p in (a,b,c)])

    def stone(levels,n,outer):
        base = len(verts)
        for r,y,shift in levels:
            verts.extend(polar(tau*(i+shift)/n,r,y) for i in range(n))
        for j in range(len(levels)-1):
            for i in range(n):
                lo = base+j*n
                a,b = lo+i,lo+(i+1)%n
                c,d = b+n,a+n
                triangles = [(a,b,c),(a,c,d)] if levels[j][2]>levels[j+1][2] else [(a,b,d),(b,c,d)]
                for k,ids in enumerate(triangles):
                    if not outer:
                        facet(ids,[opal,indigo,ice,opal,rose,indigo][(i+2*j+3*k)%6])
                        continue
                    pts = [verts[t] for t in ids]
                    center = sum(pts,Vector())/3
                    normal = (pts[1]-pts[0]).cross(pts[2]-pts[0]).normalized()
                    # Raise each table on two narrow bevels, sharing the
                    # bottom edge with its neighbour for a watertight cut.
                    edge = ids
                    start = len(faces)
                    for scale,height,m in [(.98,.0013,opal),(.956,.002,glass)]:
                        inner = tuple(range(len(verts),len(verts)+3))
                        verts.extend(center+(v-center)*scale+normal*height for v in pts)
                        for t in range(3):
                            q = (t+1)%3
                            facet((edge[t],edge[q],inner[q]),m,True)
                            facet((edge[t],inner[q],inner[t]),m,True)
                        edge = inner
                    facet(edge,glass,True)
                    # Project the table and its bevels as a single AO island.
                    u = (pts[1]-pts[0]).normalized()
                    v = normal.cross(u)
                    chart([(verts[t].dot(u),verts[t].dot(v))
                           for face in faces[start:] for t in face])
                    if k==0 and j in (1,3,5,7) and i%2==0:
                        for inset in (.17,.24):
                            path = [center+(pts[t]-center)*(1-inset)+normal*.0024 for t in (0,1,2)]
                            tube(path,.00095,opal if inset<.2 else silver,6)
        for row in (0,len(levels)-1):
            first = base+row*n
            for i in range(1,n-1):
                facet((first,first+i,first+i+1),opal)

    stone([(.008,.32,0),(.118,.516,.5),(.234,.69,0),(.291,.817,.5),
           (.319,.969,0),(.319,1.036,0),(.292,1.237,.5),(.262,1.348,0),
           (.147,1.57,.5),(.078,1.74,0),(.008,1.92,.5)],12,True)
    # The suspended, saturated core remains visible through the pale shell.
    stone([(.009,.584,0),(.092,.771,.5),(.168,.935,0),(.17,1.047,0),
           (.103,1.281,.5),(.008,1.499,0)],10,False)
    for i in range(10):
        a = i*tau/10
        path = [polar(a+twist,r,y) for twist,r,y in [(0,.01,.59),(.31,.093,.771),
                (0,.169,.935),(0,.171,1.047),(.31,.104,1.281),(0,.01,1.491)]]
        tube(path,.0035,ice if i%2 else amber)
    for y,r in [(.939,.179),(1.046,.18)]:
        hoop(y,r,.005,ice,56)
    seal("PrismCrystal",True)


if __name__ == "__main__":
    surfaces(prism=True)
    brass = finish("Champagne brass",(.96,.78,.38),texture="Spun brass")
    gold = finish("Gilt arrises",(.96,.78,.38),.94,.115)
    bronze = finish("Antique bronze",(.33,.095,.03),.91,.275)
    navy = finish("Midnight enamel",(.012,.041,.112),texture="Vitreous enamel")
    obsidian = finish("Obsidian",(.008,.012,.029),.41,.17)
    silver = finish("Platinum",(.68,.82,.96),.94,.17)
    amber = finish("Arc light",(1,.37,.03),.12,.12,3.6)
    ice = finish("Cherenkov",(.008,.73,1),.15,.04,4.55,"Spectral tracery")
    rose = finish("Orchid",(.53,.018,1),.2,.04,3.9)
    indigo = finish("Indigo cut",(.045,.024,1),.26,.04,4.2)
    opal = finish("Opal cut",(.014,.42,1),.27,.04,4.75)
    glass = finish("Dichroic quartz",(.12,.41,.86),.12,.04,texture="Dichroic facets",alpha=.39)
    pedestal()
    frame()
    focus()
    crystal()
    export("skill_prism_ricochet",{"BrassFrame":52448,"FocusRing":55776,
                                  "GroundPedestal":27300,"PrismCrystal":7504},ao_size=2048)

