"""Annihilator • the meridian and its four-sided sanctuary.
Blender 5.3 -b --factory-startup -P skill_annihilator_relics.py
Both meshes are authored at the origin for independent instancing.
"""
from pathlib import Path
import runpy

helpers = runpy.run_path(str(Path(__file__).with_name("skill_phantom_express.py")))
globals().update({k: v for k, v in helpers.items() if not k.startswith("_")})

# Reuse the same relief bake, contact pass and round-trip checks as the
# other two assemblies. Keep the custom panel and sweep charts from the train.
bullion = runpy.run_path(str(Path(__file__).with_name("skill_solar_guillotine.py")))
stone, sphere = "ArcaneMonolith", "CelestialAstrolabe"


def glyph_distance(u,v):
    """Distance to the engraved ligatures. Three different signs per tablet."""
    x = (u-.5)*2
    y = (v*3%1-.5)*2
    def line(x0,y0,x1,y1):
        a,b = x1-x0,y1-y0
        f = np.clip(((x-x0)*a+(y-y0)*b)/(a*a+b*b),0,1)
        return np.hypot(x-x0-f*a,y-y0-f*b)
    shaft = line(0,-.82,0,.82)
    lozenge = np.abs(np.abs(x)*.86+np.abs(y)*.66-.303)
    foot = np.minimum(line(-.29,-.48,0,-.76),line(.29,-.48,0,-.76))
    crown = np.minimum(line(-.49,.59,0,.31),line(.49,.59,0,.31))
    sun = np.abs(np.hypot(x,y)-.58)
    a = np.minimum.reduce([shaft,foot,lozenge,crown])
    b = np.minimum.reduce([shaft,sun,line(-.76,0,.76,0),lozenge*.94])
    c = np.minimum.reduce([shaft,line(-.59,-.52,.59,.52),line(.59,-.52,-.59,.52),
                           line(-.59,.52,.59,.52),foot])
    return np.where(v<1/3,a,np.where(v<2/3,b,c))


def enamels():
    maps = bullion["surface_maps"]("Relic", glyph_distance)
    finish = bullion["finish"]
    for index, name, color, kind, glow in [
        (gold, "Gilded orrery", bullion["BULLION"], "Brushed", .045),
        (bronze, "Antique bronze", bullion["SATIN"], "Brushed", .025),
        (navy, "Volcanic glass", (.009,.005,.028), "Peened", 0),
        (amber, "Arc light", (1,.31,.008), "Prism", 4.15),
        (ice, "Cherenkov", (.004,.78,1), "Prism", 4.45),
        (rose, "Orchid", (1,.005,.27), "Prism", 3.85),
    ]:
        finish(maps, name, color, kind, glow, material=materials[index])

    def inlay(name, color, kind, glow):
        materials.append(finish(maps, name, color, kind, glow))
        return len(materials)-1

    return (inlay("Luminous champleve", (.026,.008,.058), "Runes", 4.75),
            inlay("Alexandrite", (.32,.008,1), "Prism", 4.25),
            inlay("Star opal", (.009,.64,1), "Prism", 4.55),
            inlay("Spinel", (1,.006,.12), "Prism", 3.95))


def export_relics():
    for name, (verts, faces, assignments) in parts.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, [], faces)
        used = sorted({index for index, _ in assignments})
        for index in used:
            mesh.materials.append(materials[index])
        for poly, (index, smooth) in zip(mesh.polygons, assignments):
            poly.material_index = used.index(index)
            poly.use_smooth = smooth
        unwrap(mesh, name)
        # Preserve the sweep charts while splitting polygonal end caps for
        # MikkTSpace. Blender cannot export tangents on meshes with n-gons.
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4],
                              ngon_method='EAR_CLIP')
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))
    bullion["export_and_check"](out / "skill_annihilator_relics.glb", (stone, sphere), 114_116)


def diamond(part, center, radius, half, rotation=Matrix.Identity(3), n=10):
    """Cut table, staggered pavilion and crown facets, gold girdle."""
    def point(r,y,a):
        return Vector(center)+rotation@Vector((r*radius*cos(a),y*half,-r*radius*sin(a)))
    levels = [(.014,-1,0),(.86,-.224,.5),(1,-.028,0),(1,.028,0),(.84,.29,.5),(.015,1,0)]
    for j, (lower,upper) in enumerate(zip(levels,levels[1:])):
        for i in range(n):
            def cut(level,offset):
                r,y,t = level
                return point(r,y,tau*(i+t+offset)/n)
            v = [cut(lower,0),cut(lower,1),cut(upper,1),cut(upper,0)]
            m = [amethyst,opal,ruby,opal,ice,amethyst][(i+2*j)%6]
            add(part,gold if j==2 else m,v,[(0,1,2)])
            add(part,gold if j==2 else [opal,amethyst,rose,ice][(i+j)%4],v,[(0,2,3)])
    for level in (levels[0],levels[-1]):
        r,y,_ = level
        add(part,gold,[point(r,y,tau*i/n) for i in range(n)],
            [tuple(range(n)) if y>0 else tuple(reversed(range(n)))])


def engraved_slab(turn):
    # Cut a real recess using the same distance field as the enamel & normal.
    cols,rows = 32,96
    uv = [(i/cols,j/rows) for j in range(rows+1) for i in range(cols+1)]
    u,v = np.asarray(uv).T
    depth = np.clip((.102-glyph_distance(u,v))*12,0,1)*.022
    verts = [turn@Vector(((x-.5)*.496,.594+1.294*y,.451-.026*y-d))
             for (x,y),d in zip(uv,depth)]
    faces = []
    for j in range(rows):
        for i in range(cols):
            a = (cols+1)*j+i
            faces.append((a,a+1,a+cols+2,a+cols+1))
    panel(stone,script,verts,faces,[[uv[i] for i in face] for face in faces],True)


def sanctuary():
    # Chamfered ziggurat, inner shaft, corbelled aperture, cap cornice.
    for y,w,h,m,b in ((.073,1.266,.146,navy,.052),(.157,1.225,.043,gold,.015),
                      (.226,1.138,.102,bronze,.033),(.285,1.107,.032,ice,.01),
                      (.354,1.079,.111,navy,.034),(.43,1.021,.063,gold,.019),
                      (.495,.953,.085,bronze,.023),(.556,.907,.064,gold,.02),
                      (1.244,.792,1.367,navy,.065),(1.932,.876,.083,gold,.025),
                      (2.014,.953,.094,navy,.036),(2.077,.893,.04,gold,.013),
                      (3.191,.807,.062,gold,.02),(3.267,.884,.103,navy,.028),
                      (3.346,.929,.056,gold,.021),(3.402,.808,.057,bronze,.02)):
        box(stone,m,(0,y,0),(w,h,w),b,seg=4)
    for side in range(4):
        a = side*pi/2
        turn = Matrix.Rotation(a,3,'Y')
        def p(x,y,z):
            return turn@Vector((x,y,z))
        engraved_slab(turn)
        for s in (-1,1):
            # Recessed tablet between tapering fluted corner braces.
            for j,m in enumerate((gold,navy,gold,bronze)):
                x = .264+.045*j
                rod(stone,m,p(s*x,.572,.439-j*.011),p(s*x,1.91,.414-j*.011),
                    .023 if j==0 else .031,12,.017 if j==0 else .026)
            for j in range(7):
                y = .69+j*.183
                stud(stone,gold,p(s*.314,y,.453-.0035*j),p(0,0,1),.018)
            for y,sgn in ((.586,1),(1.896,-1)):
                path_rods(stone,gold,[p(s*.242,y,.461),p(s*.31,y+sgn*.179,.458),
                          p(s*.388,y+sgn*.271,.434),p(s*.391,y+sgn*.381,.417)],.016)
            for j in range(3):
                path_rods(stone,gold,[p(0,.316+j*.035,.559),p(s*.195,.221+j*.047,.58),
                          p(s*.452,.318+j*.047,.537)],.013,8)
            for start,sgn in ((2.09,1),(3.168,-1)):
                for j in range(2):
                    path_rods(stone,gold,[p(0,start,.371-j*.051),p(s*.197,start+sgn*.098,.365-j*.051),
                              p(s*.311,start+sgn*.324,.353-j*.051)],.021-j*.006,10)
        # One pier per corner. The four arches open onto the floating crystal.
        rod(stone,navy,p(.321,2.065,.321),p(.321,3.196,.321),.081,8,.066,False)
        for j in range(6):
            b = tau*j/6
            start = p(.321+.077*cos(b),2.067,.321+.077*sin(b))
            end = p(.321+.066*cos(b+.75),3.195,.321+.066*sin(b+.75))
            rod(stone,gold if j%3 else ice,start,end,.014,10)
        for y in (2.132,2.198,3.074,3.132):
            hoop(stone,gold,p(.321,y,.321),.078,.016,n=24,k=6)
        for j in range(9):
            stud(stone,amber,p((j-4)*.092,3.259,.439),p(0,0,1),.019)
        # Crown blades with two side spires and a central inset garnet.
        for j in (-1,0,1):
            x = .16*j
            rod(stone,gold,p(x,3.339,.438),p(x,3.646-abs(j)*.117,.482),.054,6,.007,False)
        stud(stone,ruby,p(0,3.423,.481),p(0,0,1),.042,10)
        # Pyramidion arrises, inlaid kites and meridian tip.
        rod(stone,gold,p(.357,3.62,.357),p(.007,4.139,.007),.022,10,.006)
        for s in (-1,1):
            path_rods(stone,gold,[p(0,3.681,.334),p(s*.116,3.793,.258),
                      p(0,4.012,.108)],.014)
        rod(stone,ice,p(0,3.712,.319),p(0,3.969,.143),.017,8,.007)
    diamond(stone,(0,2.631,0),.217,.419)
    for y,r,m in ((2.118,.221,bronze),(2.151,.148,ice),(2.631,.264,gold),
                  (3.112,.148,ice),(3.147,.229,bronze),(3.471,.191,ice),(3.517,.133,gold)):
        hoop(stone,m,(0,y,0),r,.015,n=56,k=8)
    box(stone,gold,(0,3.609,0),(.727,.065,.727),.022,seg=3)
    # Explicit square sections keep the cap aligned to the four sides.
    rows = [[(x*r,y,z*r) for x,z in ((1,1),(1,-1),(-1,-1),(-1,1))]
            for y,r in ((3.63,.357),(4.142,.012))]
    sweep(stone,navy,rows,4,1,False)
    add(stone,gold,rows[0]+rows[1],[(3,2,1,0),(4,5,6,7)])
    diamond(stone,(0,4.156,0),.041,.075,n=8)



def meridian(radius, tilt, yaw, rank):
    """Gold rolled lips, dark inlay, calibrated ticks, alternating jewel houses."""
    frame = Matrix.Rotation(yaw,3,'Y') @ Matrix.Rotation(tilt,3,'X')
    half = .064-.007*rank
    def point(a,r,h=0):
        return frame@Vector((r*cos(a),h,-r*sin(a)))
    n = 144
    def row(r,h):
        return [point(i*tau/n,r,h) for i in range(n)]
    profile = [(-.03,-.74),(-.019,-1),(.014,-1),(.027,-.8),
               (.027,.8),(.014,1),(-.019,1),(-.03,.74),(-.03,-.74)]
    sweep(sphere,gold,[row(radius+d,h*half) for d,h in profile],9,1)
    # The script reads around the circumference, one tablet per 45 degrees.
    uv = [[(f,8*(i+step)/n) for f,step in ((0,0),(0,1),(1,1),(1,0))] for i in range(n)]
    panel(sphere,script,row(radius+.028,-.77*half)+row(radius+.028,.77*half),
          strip(n,2),uv,True)
    for sign in (-1,1):
        rows = [row(radius+.023+.009*cos(j*tau/8),sign*half*.91+.009*sin(j*tau/8)) for j in range(9)]
        sweep(sphere,gold,rows,8,.13)
        for j in range(48):
            a = j*tau/48
            rod(sphere,bronze if j%4 else ice,point(a,radius-.024,sign*half),
                point(a,radius+(.016 if j%4==0 else -.003),sign*half),.0055,6)
    for j in range(12):
        a = (j+.5)*tau/12
        outward = point(a,1)
        center = point(a,radius+.049)
        rod(sphere,bronze,point(a,radius-.047),center,.063,16,.055)
        stud(sphere,gold,center,outward,.053,12)
        stud(sphere,[ruby,ice,amethyst,amber][(rank+j)%4],point(a,radius+.072),outward,.035,10)
        if rank < 2:
            # Pierced scallops bridge the gaps inside the gilded belt.
            for sign in (-1,1):
                path = [point(a+pi*k/60,radius-.031-.067*sin(pi*k/10),
                              sign*half*.74*cos(pi*k/10)) for k in range(11)]
                path_rods(sphere,gold,path,.007,6)
        if rank == 0:
            rot = frame @ Matrix.Rotation(a,3,'Y') @ Matrix.Rotation(-pi/2,3,'Z')
            extent = .342 if j%3==0 else .185
            diamond(sphere,point(a,radius+.095+extent*.47),.054,extent*.49,rot,8)
            for sign in (-1,1):
                for k in range(3):
                    rod(sphere,gold,point(a+sign*.048,radius+.009),
                        point(a+sign*(.031+k*.041),radius+extent*(.97-.186*k)),.021,8,.003,False)
                path_rods(sphere,gold,[point(a+sign*.063,radius+.022),
                          point(a+sign*.082,radius+.081),point(a,radius+.104+extent*.85)],.01,8)


def astrolabe():
    for rank, (r,tilt,yaw) in enumerate(((1.05,.31,.48),(.879,1.12,-.38),
                                          (.719,-.85,.86),(.553,1.59,1.18))):
        meridian(r,tilt,yaw,rank)
    diamond(sphere,(0,0,0),.249,.441,n=12)
    for y,r,m,t in ((0,.288,gold,.013),(-.045,.282,ice,.006),(.045,.282,ice,.006),
                    (-.353,.089,gold,.012),(.353,.089,gold,.012)):
        hoop(sphere,m,(0,y,0),r,t,n=64,k=8)
    for i in range(12):
        a = tau*i/12
        def polar(r,y):
            return (r*cos(a),y,-r*sin(a))
        stud(sphere,ruby,polar(.289,0),polar(1,0),.025,12)
        for sign in (-1,1):
            path_rods(sphere,gold,[polar(.287,0),polar(.331,.082*sign),
                      polar(.185,.168*sign),polar(.089,.353*sign)],.009,8)


if __name__ == '__main__':
    script, amethyst, opal, ruby = enamels()
    sanctuary()
    astrolabe()
    export_relics()

