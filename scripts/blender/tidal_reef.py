"""A hand-composed, vertex-coloured outer reef for the Tidal Observatory."""
from math import sin, cos, pi, tau, hypot, exp, atan2
from random import Random

import bpy
from mathutils import Vector as V, noise
from prop_mesh import point

UP = V((0,1,0))


def dye(rgb):
    # Store the display palette directly in the normalized vertex attribute.
    return V(tuple(c/255 for c in bytes.fromhex(rgb)))


SHALE, BASALT, SLATE, JADE, MOSS, AQUA = map(dye,(
    "071a3c","16405e","3b7f97","18606b","3c9a86","66efe2"))
PALETTES = [
    ("8c295b","ec5869","ffb585"), ("674387","c16dd4","ffb9ea"),
    ("a1424c","f98148","ffdb89"), ("155e77","25bdae","b8ffe2")]
PALETTES = [tuple(map(dye,colors)) for colors in PALETTES]
# The sea dome of the low-tide walk (tidal_crossing.py) in hall metres. From in
# there the reef is seen close by and from behind.
DOME = V((-14.813,0,-13.196))
WALK = V((-9.125,0,-9.29))


def ease(t):
    return t*t*(3-2*t)


class Garden:
    def __init__(self):
        self.rand = Random(34717)
        self.detail = Random(64)    # weathering only, never the layout
        self.treads = []
        self.close = []             # rocks the dome looks at
        self.stones = []            # every rock with its own faces
        self.v, self.c, self.f, self.halo = [], [], [], []
        self.counts = dict(fans=0, thickets=0, sponges=0, stone=0, motes=0)

    def vertex(self, p, color, stone=False):
        # Keep the outer silhouettes below the orbiting silver shoal.
        # The tall colonies are restricted to the inside of that orbit.
        q = self.base + self.across*p.x + UP*p.y + self.out*p.z
        assert p.z>2.39 or q.y<.72, (q,p)
        radius = hypot(q.x,q.z)
        assert radius>30 or (q.y<3.32 and (radius<19.25 or q.y<2.02)), (q,p)
        self.v.append(point(q))
        assert hypot(q.x-DOME.x,q.z-DOME.z)>2.36 or q.y<-1.0, ("in the dome",q)
        # Alpha 0 asks reef_garden.gdshader for its rock grain.
        self.c.append((*color,0.0 if stone else 1.0))
        return len(self.v)-1

    def join(self,a,b):
        for i in range(len(a)):
            self.f.append((a[i-1],a[i],b[i],b[i-1]))

    def world(self,p):
        return self.base + self.across*p.x + UP*p.y + self.out*p.z

    def away(self,p):
        """Metres on the plan from the dome's middle."""
        q = self.world(p)
        return hypot(q.x-DOME.x,q.z-DOME.z)

    def rock(self,p,r,n=6,far=False):
        """A weathered boulder: undercut ledges, clefts and worn holes.

        The drawn shades and radii come from the garden's own random stream,
        exactly as many as ever, so every coral keeps its place and shape.
        Rocks near the sea dome keep that form too, but with a finer skin and
        with their backs.
        """
        self.counts['stone'] += 1
        phase = self.rand.random()*tau
        crown = MOSS if far else JADE.lerp(MOSS,self.rand.random()*.65)
        lobes = [self.rand.uniform(.78,1.08) for i in range(n)]
        for _ in range(8*n):
            self.rand.random()
        big = r.x > 2 and not far
        seed = V((self.counts['stone']*3.71,phase,1.3))
        cols, ledges = (26,4) if big else (14,2)
        holes = [(self.detail.uniform(pi,tau),self.detail.uniform(-.55,.6),self.detail.uniform(.17,.30))
                 for _ in range(0 if far else 4 if big else 1)]
        # Rows climb each ledge: undercut, face, lip, then the flat tread.
        rows = [(-1.0,.84,.5,0)]
        for step in range(ledges):
            low, high = (-1+1.86*(step+u)/ledges for u in (0,1))
            for t,width,tone,tread in ((.10,.86,.34,0),(.55,.95,.74,0),(.84,1.05,1.0,0),(1.0,1.03,1.12,1)):
                h = low+(high-low)*t
                plan = 1.0 if h<-.1 else 1-.42*((h+.1)/.96)**2.2
                rows.append((h,plan*width,tone,tread))
        rows.append((.92,.36,1.12,1))
        skin = self.away(p)-max(r.x,r.z) < (11 if far else 6.5)
        if skin:
            coarse = []
            for h,width,tone,tread in rows:
                ring = []
                for i in range(cols):
                    a = tau*i/cols
                    u = (a-phase)/tau*n
                    lobe = lobes[int(u)%n]*(1-u%1)+lobes[(int(u)+1)%n]*(u%1)
                    way = V((cos(a),h,sin(a)))
                    rough = noise.noise(way*1.9+seed)
                    fine = noise.noise(V((way.x*4.3,h*2.2,way.z*4.3))+seed)
                    d = width*(.45+.55*lobe)*(1+.17*rough+.10*fine)
                    lift = .05*fine+(.07*rough if h>-.9 else 0)
                    ring.append(p+V((r.x*(d*cos(a)+.09*h),r.y*(h+lift),r.z*d*sin(a))))
                coarse.append(ring)
            foothold = [(coarse[i][j],r) for i in range(1,len(rows)-1) for j in range(cols)
                        if rows[i][3] and coarse[i][j].z<p.z-.25*r.z and coarse[i][j].y>-1.6]
            cols = 48 if big else 28 if far else 32
            tight = []
            for a,b in zip(rows,rows[1:]):
                for step in range(2):
                    t = ease(step/2)
                    tight.append(tuple(a[k]+(b[k]-a[k])*(t if k else step/2) for k in range(3))+(a[3],))
            last = rows[-1]
            rows = tight+[last,(last[0]+.05,last[1]*.72,last[2],1),(last[0]+.075,last[1]*.36,last[2],1)]
        grid, shade = [], []
        for h,width,tone,tread in rows:
            ring, tones = [], []
            for i in range(cols):
                a = tau*i/cols
                u = (a-phase)/tau*n
                lobe = lobes[int(u)%n]*(1-u%1)+lobes[(int(u)+1)%n]*(u%1)
                way = V((cos(a),h,sin(a)))
                rough = noise.noise(way*1.9+seed)
                fine = noise.noise(V((way.x*4.3,h*2.2,way.z*4.3))+seed)
                d = width*(.45+.55*lobe)*(1+.17*rough+.10*fine)
                dark = 1.0
                for at,level,size in holes:
                    turn = (a-at+pi)%tau-pi
                    near = exp(-((turn*(1.6 if big else 1.0))**2+(h-level)**2)/size**2)
                    d *= 1-.30*near
                    dark *= 1-.72*near
                lift = .05*fine+(.07*rough if h>-.9 else 0)
                q = p+V((r.x*(d*cos(a)+.09*h),r.y*(h+lift),r.z*d*sin(a)))
                if skin:
                    # Thin beds, knuckles and pits, in metres on every size.
                    bed = (q.y*4.1+.8*noise.noise(q*.9+seed))%1
                    knob = noise.noise(q*3.7+seed)
                    pit = max(0,noise.noise(q*6.3-seed)-.22)
                    worn = .055*knob+.030*noise.noise(q*8.9+seed)-.060*exp(-((bed-.5)/.13)**2)-.16*pit
                    q += V((cos(a),0,sin(a)))*worn*(1 if h<.9 else .3)+UP*(.03*knob if h>.6 else 0)
                    dark *= (1-.55*exp(-((bed-.5)/.13)**2))*(1-min(.75,2.4*pit))*(1.16+.5*knob)
                    if self.away(q) < 2.6:
                        q.y = min(q.y,-1.2)     # clear of the dome's floor
                ring.append(q)
                tones.append((tone*dark*(1+.30*fine),tread))
            grid.append(ring)
            shade.append(tones)
        # Bake a soft skylight, plus the hall's glow on faces near the glass.
        def color(i,j):
            q = grid[i][j]
            du = grid[i][(j+1)%cols]-grid[i][j-1]
            dv = grid[min(i+1,len(grid)-1)][j]-grid[max(i-1,0)][j]
            normal = dv.cross(du).normalized()
            tone,tread = shade[i][j]
            height = (q.y-p.y)/r.y
            pigment = SHALE.lerp(BASALT,min(1,.55+.6*max(0,height+.6))).lerp(SLATE,.62*max(0,tone-.55)+.2*max(0,normal.y))
            growth = noise.noise(q*1.35+seed)
            if tread or growth>.24:
                pigment = pigment.lerp(crown,min(.85,.25+.55*tread+1.1*max(0,growth)))
            if skin:
                # Crusts of coralline and lichen, a hand wide.
                crust = noise.noise(q*2.6+seed*1.7)
                if crust>.18:
                    pigment = pigment.lerp(PALETTES[1][0] if noise.noise(q*.7-seed)>0 else SLATE,min(.55,2.6*(crust-.18)))
            return pigment*max(.40 if skin else .22,tone*(.70+.42*max(0,normal.y)+.24*max(0,-normal.z)))
        index = {}
        first = len(self.f)
        def corner(i,j):
            if (i,j) not in index:
                index[i,j] = self.vertex(grid[i][j],color(i,j),stone=True)
            return index[i,j]
        for i in range(1,len(grid)):
            for j in range(cols):
                k = (j+1)%cols
                a,b,c,d = grid[i-1][j],grid[i-1][k],grid[i][k],grid[i][j]
                normal = (c-a).cross(b-d)
                # Nobody sees the seaward backs or what the sand covers.
                if normal.length<1e-9 or (normal.normalized().z>.5 and not skin) or max(a.y,b.y,c.y,d.y)<-2.05:
                    continue
                self.f.append((corner(i-1,j),corner(i-1,k),corner(i,k),corner(i,j)))
        self.f.append(tuple(corner(len(grid)-1,j) for j in range(cols)))
        self.stones.append((self.base,self.across,self.out,p,r,grid,first,len(self.f)))
        if skin:
            self.close.append((self.base,self.across,self.out,p,r,far,grid))
            if not far:
                self.treads += foothold
        elif not far:
            # Ledges that can carry a tuft of growth.
            self.treads += [(grid[i][j],r) for i in range(1,len(grid)-1) for j in range(cols)
                            if rows[i][3] and grid[i][j].z<p.z-.25*r.z and grid[i][j].y>-1.6]

    def tuft(self,root=None):
        """Finger sponges and cup corals, a hand high, on the open ledges."""
        sides = 8 if root else 6
        root = root or self.detail.choice(self.treads)[0]
        dark,mid,light = PALETTES[self.detail.randrange(4)]
        size = self.detail.uniform(.12,.24)
        root = root-UP*(.06 if sides>6 else .03)+V((0,0,.05))
        cup = self.detail.random()<.4
        for j in range(1 if cup else 4):
            a = tau*j/4+self.detail.random()
            lean = V((cos(a),0,sin(a)-.3))*(0 if cup else .45)
            tip = root+(UP*self.detail.uniform(.6,1.1)+lean)*size
            widths = (.10,.24,.30) if cup and sides>6 else (.10,.34,.44) if cup else (.15,.12,.07)
            ring = None
            for q,w,c in zip((root,root.lerp(tip,.6),tip),widths,(dark,mid,light)):
                row = [self.vertex(q+size*w*V((cos(tau*m/sides),0,sin(tau*m/sides))),c*.8) for m in range(sides)]
                if ring:
                    self.join(ring,row)
                ring = row
            self.f.append(tuple(ring))

    def ribbon(self,pts,widths,colors):
        # Wide near the root, broadside to the glass and gently folded.
        for i,p in enumerate(pts):
            axis = pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]
            edge = V((axis.y,-axis.x,.16*axis.length)).normalized()*widths[i]
            row = self.vertex(p-edge,colors[i]*.82),self.vertex(p+edge,colors[i])
            if i:
                self.f.append((*last,*reversed(row)))
            last = row

    def fan(self,base,size,hue):
        self.counts['fans'] += 1
        dark,mid,light = PALETTES[hue]
        twist = self.rand.uniform(-.36,.36)
        def spine(t,a):
            u = a*(1.03-.25*t+.07*sin(4*t+a))
            x = t*sin(u)
            return base+size*V((x+.12*t*t,t*cos(u),twist*x+.1*sin(6*x)*t))
        previous = None
        for i in range(10):
            a = (i-4.5)*.332+self.rand.uniform(-.04,.04)
            tip = self.rand.uniform(.83,1.05)
            stem = [spine(t,a) for t in (0,.26,.53,.76,tip)]
            self.ribbon(stem,[size*w for w in (.047,.035,.024,.014,.006)],
                        [dark,dark,mid,mid,light])
            if previous:
                for j in (1,2,3):
                    q = previous[j].lerp(previous[j+1],.44)
                    self.ribbon([stem[j],q,stem[j+1]],[.009*size]*3,[mid,mid,mid if j<3 else light])
            for side in (-1,1):
                end = stem[3]+(stem[4]-stem[3])*.83+V((side*.103,.015,.04))*size
                self.ribbon([stem[2].lerp(stem[3],.42),stem[3].lerp(end,.47),end],
                            [.016*size,.011*size,.004*size],[mid,mid,light])
            previous = stem

    def tube(self,centers,widths,colors,n):
        phase = self.rand.random()
        for j,p in enumerate(centers):
            row = []
            for i in range(n):
                a = tau*i/n+phase
                row.append(self.vertex(p+widths[j]*V((cos(a),0,sin(a))),colors[j]*(.9+.1*cos(a))))
            if j:
                self.join(last,row)
            last = row
        self.f.append(tuple(row))

    def sponge(self,p,r,hue):
        self.counts['sponges'] += 1
        base,mid,lip = PALETTES[hue]
        for j in range(4):
            a = tau*j/4+self.rand.uniform(-.35,.35)
            side = V((cos(a),0,sin(a)))
            h = self.rand.uniform(.39,.85)*r
            w = r*self.rand.uniform(.084,.135)
            foot = p+side*r*.067
            mouth = foot+side*h*.29+UP*h
            self.tube([foot,foot.lerp(mouth,.58),mouth-UP*.039,mouth,mouth-UP*.013,mouth-UP*.14*r],
                      [w*.57,w,w*.91,w,w*.67,w*.54],[base,mid,mid,lip,lip,SHALE],12 if self.away(p)<8 else 7)
            self.halo.append((self.base+self.across*mouth.x+UP*mouth.y+self.out*mouth.z,mid))

    def antlers(self,p,r,hue):
        self.counts['thickets'] += 1
        dark,mid,tip = PALETTES[hue]
        for j in range(6):
            a = 2.4*j
            across = V((cos(a),0,sin(a)))*r
            end = p+UP*r*self.rand.uniform(.52,1.07)+across*self.rand.uniform(.29,.66)
            elbow = p.lerp(end,.58)+across*.075
            self.tube([p,elbow,end-UP*r*.054,end],[r*w for w in (.088,.052,.036,.015)],
                      [dark,mid,mid,tip],5)
            for sign in (-1,1):
                toe = elbow+V((sign*.185,.22+self.rand.uniform(-.04,.1),-.08))*r
                self.tube([elbow,toe-UP*r*.088,toe],[r*w for w in (.046,.033,.014)],[mid,mid,tip],4)

    def colony(self,x,y,depth,kind,hue,s):
        p = V((x,y,depth))
        # A continuous foundation under the overlapping limestone benches.
        self.rock(V((x,(y-2.4)*.5,depth)),V((2.9,(y+2.4)*.5,1.41)),8)
        self.rock(p-UP*.21,V((1.45,.55,.72)))
        self.rock(p+V((-.98,-.41,-.29)),V((.76,.53,.61)))
        self.rock(p+V((1.16,-.55,-.16)),V((.86,.67,.68)))
        for _ in range(5):
            self.tuft()
        self.treads.clear()
        base = p+V((.0,.135,0))
        if kind=='fan':
            self.fan(base,s,hue)
            self.sponge(base+V((-.89,-.31,-.29)),.82,(hue+2)%4)
        elif kind=='horn':
            self.antlers(base,s,hue)
            self.fan(base+V((1.06,-.4,.08)),s*.68,(hue+1)%4)
        else:
            self.sponge(base,s,hue)
            self.antlers(base+V((-.83,-.32,-.13)),s*.49,3)

    def wall(self,index,yaw,origin):
        self.base = V(origin)
        self.across = V((cos(yaw),0,-sin(yaw)))
        self.out = V((-sin(yaw),0,-cos(yaw)))
        # Inward-facing pairs leave a window of negative space around the
        # near school. On the east wall local +X corresponds to world +Z.
        positions = [
            [-10.9,-7.1,-3.6,-.48,3.8,7.3,10.7],
            [-10.5,-7.8,-3.9,-1.1,2.6,6.1,10.2],
            [-9.2,-5.6,-2.2,1.0,5.5,9.0],
            [-8.8,-5.4,-1.4,2.55,5.85,9.1],
        ][index]
        for j,x in enumerate(positions):
            mode = (j+2*index)%3
            hue = (j+index)%4
            depth = (4.21,4.76,4.37)[mode]
            low = hypot(abs(x)+1.85,abs(self.base.x+self.base.z)+depth+.92)>19.22
            y = (.74 if low else self.rand.uniform(1.0,1.55))
            size = (.85 if low else self.rand.uniform(1.15,1.38))
            self.colony(x,y,depth,['fan','horn','tube'][mode],hue,size)
        for j in range(10):
            x = j*4.7-20+self.rand.uniform(-1,1)
            self.rock(V((x,-1.15,self.rand.uniform(14,19))),
                      V((self.rand.uniform(2.7,5),self.rand.uniform(1.35,2.84),3.0)),6,True)
        # Motes stay behind all fish and whales. Light scatter is static
        # in Low. Normal gets a slight pulse from the shared caustic field.
        for i in range(64):
            p = V((self.rand.uniform(-19,19),self.rand.uniform(1.42,9.4),self.rand.uniform(20,31)))
            s = self.rand.uniform(.014,.041)
            self.f.append(tuple(self.vertex(p+v*s,AQUA) for v in (UP,V((1,0,0)),-UP,V((-1,0,0)))))
            self.counts["motes"] += 1

    def dress_dome(self):
        """Growth on the side of the rocks that only the sea dome sees."""
        self.rand = Random(911)
        self.detail = Random(912)
        spots = []
        for k,(base,across,out,p,r,far,grid) in enumerate(self.close):
            if far:
                continue
            for i in range(2,len(grid)-3,2):
                for j in range(0,len(grid[i]),3):
                    q = grid[i][j]
                    flat = (grid[i+1][j]-grid[i-1][j]).normalized()
                    if abs(flat.y)>.45:
                        continue    # too steep to hold anything
                    w = base+across*q.x+UP*q.y+out*q.z
                    if q.y<-1.3 or not 2.95<hypot(w.x-DOME.x,w.z-DOME.z)<6.5:
                        continue
                    hidden = False
                    for m,(b2,a2,o2,p2,r2,_,_) in enumerate(self.close):
                        d = w-b2
                        e = V((d.dot(a2)-p2.x,d.y-p2.y,d.dot(o2)-p2.z))
                        hidden = hidden or m!=k and (e.x/r2.x)**2+(e.y/r2.y)**2+(e.z/r2.z)**2<1.05
                    if not hidden:
                        spots.append((k,q,w))
        self.rand.shuffle(spots)
        taken = []
        for k,q,w in spots:
            if any((w-t).length<(.62 if len(taken)<9 else .3) for t in taken):
                continue
            self.base,self.across,self.out = self.close[k][:3]
            if len(taken)<9 and q.y<.1 and hypot(w.x-DOME.x,w.z-DOME.z)>3.0:
                size,hue = self.rand.uniform(.34,.5),self.rand.randrange(4)
                (self.sponge,self.antlers,self.fan)[len(taken)%3](q-UP*.05,size,hue)
            else:
                self.tuft(q)
            taken.append(w)
            if len(taken)>=34:
                break
        print("DOME rocks",len(self.close),"spots",len(spots),"growth",len(taken))

    def carve(self):
        """Drop the faces that lie wholly inside a neighbouring rock."""
        def within(q,stone):
            base,across,out,p,r,grid,_,_ = stone
            d = q-base
            x,y,z = d.dot(across)-p.x,d.y,d.dot(out)-p.z
            if abs(x)>1.3*r.x or abs(z)>1.3*r.z or not p.y-r.y<y<p.y+r.y:
                return False
            x -= r.x*.09*(y-p.y)/r.y
            j = round(atan2(z/r.z,x/r.x)/tau*len(grid[0]))%len(grid[0])
            reach = [hypot(row[j].x-p.x-r.x*.09*(y-p.y)/r.y,row[j].z-p.z) for a,row in zip(grid[1:],grid)
                     if min(a[j].y,row[j].y)-.02<=y<=max(a[j].y,row[j].y)+.02]
            return bool(reach) and hypot(x,z)<.95*min(reach)-.02
        gone = set()
        places = [s[0]+s[1]*s[3].x+UP*s[3].y+s[2]*s[3].z for s in self.stones]
        for k,stone in enumerate(self.stones):
            near = [other for m,other in enumerate(self.stones) if m!=k and
                    hypot(places[m].x-places[k].x,places[m].z-places[k].z)<1.3*(max(stone[4].x,stone[4].z)+max(other[4].x,other[4].z))]
            hidden = {}
            for n in range(stone[6],stone[7]):
                for i in self.f[n]:
                    if i not in hidden:
                        x,z,y = self.v[i]
                        hidden[i] = any(within(V((x,y,-z)),other) for other in near)
                if all(hidden[i] for i in self.f[n]):
                    gone.add(n)
        print("REEF hidden faces",len(gone),"of",len(self.f),"near rocks",sum(s[7]-s[6] for s in self.stones if any(s[5] is c[6] for c in self.close)),"all rocks",sum(s[7]-s[6] for s in self.stones),"gone near",sum(1 for s in self.stones for n in range(s[6],s[7]) if n in gone and any(s[5] is c[6] for c in self.close)))
        self.f = [f for n,f in enumerate(self.f) if n not in gone]

    def bake(self):
        geo = bpy.data.meshes.new("ReefGarden")
        geo.from_pydata(self.v,[],self.f)
        assert not geo.validate()
        geo.update()
        for poly in geo.polygons:
            poly.use_smooth=True
        color = geo.color_attributes.new(name="COLOR_0",type="FLOAT_COLOR",domain="POINT")
        for i,(x,z,y) in enumerate(self.v):
            pigment = V(self.c[i][:3])
            if y<2.9 and self.halo:
                q = V((x,y,-z))
                for lamp,light in self.halo:
                    if abs(lamp.x-x)<.83 and abs(lamp.z+z)<.83:
                        pigment += light*(.045*exp(-6*(lamp-q).length_squared))
            color.data[i].color = (*[min(1,a) for a in pigment],self.c[i][3])
        obj = bpy.data.objects.new("ReefGarden",geo)
        bpy.context.collection.objects.link(obj)
        geo.calc_loop_triangles()
        print("REEF",self.counts,"triangles",len(geo.loop_triangles))


def build(walls):
    garden = Garden()
    for index,(yaw,origin,_,_) in enumerate(walls):
        garden.wall(index,yaw,origin)
    garden.dress_dome()
    garden.carve()
    garden.bake()
