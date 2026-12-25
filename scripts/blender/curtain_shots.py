"""Curtain Call / moving confetti and the afterimage of the eclipse.

Offline Blender 5.3 authoring, no playback or render. Pass a clean output directory
after --. The two GLBs start at the travelling paper cue. The assembly .blend
takes its timeline and packed sound from Curtain Call.blend in that directory.
All coordinates are metres, +Y forward and Z up before glTF basis conversion.
"""
from pathlib import Path
import sys, json, random, hashlib, struct
from math import pi, tau, sin, cos, exp, sqrt, radians, floor, atan2
from collections import defaultdict
import bpy
from mathutils import Vector as V, Matrix, Quaternion as Q

OUT=Path(sys.argv[sys.argv.index("--")+1]).resolve()
BEATS=json.loads((OUT/'cues.json').read_text(encoding='utf8'))
X,Y,Z,O=V((1,0,0)),V((0,1,0)),V((0,0,1)),V((0,0,0))
OFF=(O,Q(),(.0001,)*3)
FPS=60
JAM=['FF337C','ED115B','FA52DB','FF6E38','FFAD23','FFDB51','FFEE9E','01C6F7',
     '4BFADD','328CFF','AE73FF','F599FF','FFD538','FEC874','24E3E7','FFFAE6']
# A dark occluder, matte folded paper, rim foil and four luminous inks.
INK, CARD, FOIL, HOT, GOLD, MINT, IRIS, FUCHSIA, DIM = range(9)
LIGHT=(GOLD,MINT,FUCHSIA,IRIS,HOT)
names=('Eclipse','Paper','Foil','White gold','Honey','Ice','Violet','Cerise','Dusk')
colors=('0F0A28','FFFFFF','FFFFFF','FFF1D3','FF922A','23DDFF','8F38FF','FD237B','33146F')
intensity=(0.,0.,0.,4.8,2.85,3.3,3.75,3.1,.38)

def sat(x): return min(1.,max(0.,x))
def smooth(x):
    x=sat(x)
    return x*x*(3-2*x)
def spread(x):
    return 1-(1-sat(x))**3
def radial(a): return V((cos(a),0,sin(a)))
def theta(a): return V((-sin(a),0,cos(a)))
def scalar(a): return (a,a,a)
def lerp(a,b,t): return a+(b-a)*t
def colour(hexcol):
    rgb=[int(hexcol[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(c/12.92 if c<.04045 else ((c+.055)/1.055)**2.4 for c in rgb)+(1.,)
def basis(d,guide):
    forward=d.normalized()
    across=guide-forward*forward.dot(guide)
    if across.length<.00001: across=X if abs(forward.x)<.5 else Z
    across=across.normalized()
    normal=across.cross(forward).normalized()
    return Matrix((forward.cross(normal),forward,normal)).transposed().to_quaternion()
def tilt(a,b,c):
    return Q(Y,a)@Q(X,b)@Q(Z,c)
def dip(t,width):
    return exp(-((t/max(width,.001))**2))

class Art:
    def __init__(self,large):
        self.large=large
        self.name='RiftFinale' if large else 'RiftBurst'
        self.n=330 if large else 108
        self.impact=26 if large else 13
        self.depth=5.55 if large else 3.24
        self.radius=1.0 if large else .63
        cue=BEATS['cues']['finale' if large else 'burst_1']
        self.taps=[round(t['sample']/800)-cue['release_frame'] for t in cue['echoes']]
        self.pts=[]
        self.rgb=[]
        self.faces=[]
        self.indices=[]
        self.weights=[]
        self.track={}
        self.rng=random.Random(641340 if large else 14114)
        self.count=defaultdict(int)

    def key(self,name,func):
        if name in self.track: raise ValueError(name)
        self.bone=name
        vals=[]
        for f in range(self.n+1):
            pos,rot,sc=func(f)
            scale=scalar(sc) if isinstance(sc,(float,int)) else sc
            vals.append((tuple(pos),tuple(rot),tuple(max(.0001,float(a)) for a in scale)))
        self.track[name]=vals

    def v(self,p,c='FFFFFF',bind=None):
        self.pts.append(tuple(p))
        self.rgb.append(colour(c))
        self.weights.append(bind if bind else ((self.bone,1.),))
        return len(self.pts)-1

    def face(self,inds,mat):
        self.faces.append(inds)
        self.indices.append(mat)

    def chip(self,p,w,h,q,c,star=False,mat=CARD):
        # A crease with two independently lit faces and a bright corner.
        self.count['paper']+=1
        if star:
            mid=self.v(p+q@V((0,-w*.29,0)),c)
            ids=[self.v(p+q@radial(i*tau/10)*(w if i%2==0 else .48*w),c) for i in range(10)]
            for i in range(10):self.face([mid,ids[i],ids[(i+1)%10]],mat if i<8 else FOIL)
            return
        last=None
        for j,(x,y) in enumerate([(-w,0),(-.06*w,-.40*w),(w,.04*w)]):
            row=[self.v(p+q@V((x,y,z)),c) for z in (-h+.09*x,h-.12*x)]
            if last:self.face([last[0],row[0],row[1],last[1]],mat if j==1 else FOIL)
            last=row

    def arc(self,r,y,a,b,width,mat,steps=48,taper=0.,sweep=0.,wobble=0.):
        prev=None
        for i in range(steps+1):
            u=i/steps
            ang=lerp(a,b,u)
            rr=r+sweep*u+wobble*sin(ang*3)
            w=width*(1-taper+taper*sin(pi*u)**.72)
            row=[self.v(radial(ang)*(rr+v*w)+Y*(y+wobble*cos(ang*2))) for v in (-.5,.5)]
            if prev:self.face([prev[0],row[0],row[1],prev[1]],mat)
            prev=row

    def prism(self,p,a,b,c,mat):
        tip=self.v(p+b)
        tail=self.v(p-b)
        ring=[self.v(p+v) for v in (a,c,-a,-c)]
        for i in range(4):
            self.face([tail,ring[(i+1)%4],ring[i]],mat)
            self.face([tip,ring[i],ring[(i+1)%4]],mat)

    def disk(self,r,mat):
        mid=self.v(O)
        rim=[self.v(radial(i*tau/80)*r) for i in range(80)]
        for i in range(80):
            self.face([mid,rim[i],rim[(i+1)%80]],mat)

    def ball(self,r,mat):
        rows=[]
        for h in range(10):
            a=-pi*.495+h*.99*pi/9
            row=[self.v(Y*(r*sin(a))+radial(j*tau/32)*(r*cos(a))) for j in range(32)]
            if rows:
                for j in range(32):self.face([rows[-1][j],rows[-1][(j+1)%32],row[(j+1)%32],row[j]],mat)
            rows.append(row)

    def seed(self):
        # A miniature solar eclipse pinches shut at the far end of the silk.
        for j in range(3 if self.large else 1):
            t0=(0,8,18)[j]
            span=self.impact-(0,3,9)[j]
            r0=(.139 if self.large else .107)*(1-.18*j)
            def move(f):
                v=(f-t0)/span
                if v<0 or v>=1.07:return OFF
                u=sat(v)
                a=tau*u+j*tau/3
                p=Y*(self.depth*(1.24*u-.24*u*u)+.055)+radial(a)*(.23*sin(pi*u))
                scale=r0*(.84+.38*sin(pi*u)+.95*smooth((u-.79)/.19))*(1-smooth((v-.966)/.098))
                return p,Q(Y,a*-2.4),scale
            self.key('Comet_%02d'%j,move)
            self.ball(.86,INK)
            self.arc(.92,-.05,0,tau,.22,(IRIS,MINT,FUCHSIA)[j],56)
            self.arc(1.025,-.07,0,tau,.054,HOT,60)
            for i in range(7):
                a=tau*i/7
                self.prism(radial(a)*1.15-Y*.04,theta(a)*.073,radial(a)*.36,Y*.04,GOLD if i%2 else HOT)

    def streamers(self):
        # Moving sections of twisted silk. Each row between adjacent joints
        # shares their transforms, avoiding gaps, even during the fastest rise.
        limit=5 if self.large else 3
        count=7 if self.large else 6
        for band in range(limit):
            paint=(MINT,FUCHSIA,GOLD,IRIS,HOT)[band]
            t0=(0,0,8,8,18)[band] if self.large else (0,1,2)[band]
            end=self.impact+(.0 if band<2 else 4 if band<4 else 9)
            a0=tau*band/limit
            twist=(1 if band%2==0 else -1)*tau*(.84 if self.large else .63)
            life=end-t0
            train=.66*life
            def path(v):
                f=sat(v)
                a=a0+twist*(f+.045*sin(pi*f))
                w=(.095+.57*sin(pi*f)**.86)*self.radius
                return Y*(self.depth*(f*1.24-.24*f*f)+.044)+radial(a)*w
            row=None
            for j in range(count):
                name='Ribbon_%02d_%02d'%(band,j)
                def move(f):
                    v=(f-t0-train*j/(count-1))/life
                    if v<-.08 or v>1.08:
                        return path(v),Q(),.0001
                    p=path(v)
                    d=path(v+.002)-path(v-.002)
                    if d.length<.000001:d=Y
                    twist2=1.16*sin(v*5.34+band)+.93*j/(count-1)
                    q=basis(d,theta(a0+twist*v))@Q(Y,twist2)
                    w=smooth((v+.035)/.097)*(1-smooth((v-.88)/.14))
                    return p,q,w*(.58+.53*sin(pi*(j+.5)/count))
                self.key(name,move)
                width=self.radius*(.036 if band<4 else .021)
                if j==count-1:width*=.15
                for sample in range(3 if j<count-1 else 1):
                    t=sample/3.
                    bind=((name,1-t),('Ribbon_%02d_%02d'%(band,j+1),t)) if t else None
                    strip=[self.v(X*(w*width)+Z*z,bind=bind)
                           for w,z in [(-1,0),(-.61,0),(.61,.012),(1,0)]]
                    if row:
                        for i,mat in enumerate((HOT,paint,paint if band%2 else IRIS)):
                            self.face([row[i],row[i+1],strip[i+1],strip[i]],mat)
                    row=strip
            self.count['silk']+=1

    def fly(self):
        # Short-lived rotating packets occupy the negative space between ribbons.
        for i in range(16 if self.large else 8):
            start=(i*5)%19 if self.large else i%4
            length=self.impact+self.rng.uniform(-3,4)
            a0=i*2.39996
            spin=(1 if i%2 else -1)*self.rng.uniform(3.75,8.6)
            width=self.rng.uniform(.23,.95)*self.radius
            def move(f):
                t=(f-start)/length
                if t<0 or t>=1:return OFF
                spin0=a0+spin*t
                loc=radial(spin0)*(.06+width*sin(pi*t))
                loc+=Y*(.09+self.depth*t*(1.22-.22*t))
                return loc,tilt(-spin0,t*pi*2,spin0*.72),(.32+.71*spread(t/.24))*(1-smooth((t-.76)/.24))
            self.key('Flurry_%02d'%i,move)
            for j in range(6):
                co=V((self.rng.uniform(-.10,.10),self.rng.uniform(-.24,.24),self.rng.uniform(-.13,.14)))
                self.chip(co,.025,.041,tilt(i+j,.89*j,j*.32),self.rng.choice(JAM),j%6==2)
            self.prism(O,.012*X,.156*Y,.018*Z,LIGHT[i%4])

    def bloom(self):
        rng=self.rng
        big=self.large
        center=Y*self.depth
        size=self.radius
        at=self.impact
        # The dark solar core and its iridescent rim breathe at the long delays.
        def pulse(f):
            return sum(dip(f-v,3.6)*(.91**k) for k,v in enumerate(self.taps) if v>=at)
        def rose(f):
            age=f-at
            life=199 if big else 51
            if age<-3 or age>=life:return OFF
            t=sat(age/life)
            r=(.15+spread((age+1)/11)*.85)*(.80+.26*pulse(f))*(1-smooth((t-.40)/.60))
            return center,Q(Y,age*.032+1.07*sin(age*.026)),size*r
        self.key('Totality',rose)
        self.ball(.407,INK)
        self.arc(.434,-.060,0,tau,.070,IRIS,112)
        self.arc(.458,-.071,0,tau,.019,HOT,112)
        self.arc(.512,-.013,0,tau,.013,FUCHSIA,104)
        for i in range(42):
            a=i*tau/42
            h=rng.uniform(.074,.18) if i%3 else rng.uniform(.15,.32)
            self.prism(radial(a)*(.477+.5*h)-Y*.014,theta(a)*.018,radial(a)*(h*.51),Y*.023,IRIS if i%3 else HOT)
        # Split, gold-edged lens leaves. Each arc has geometric thickness and
        # broken writing along its outer radius, with no billboard sprites.
        for i in range(3 if big else 2):
            def turn(f):
                age=f-at-2*i
                life=(185 if big else 48)-i*4
                if age<0 or age>life:return OFF
                u=age/life
                s=spread(age/13)*(1-smooth((u-.44)/.56))
                spin=(1 if i%2==0 else -1)*(i+age*.041+.28*sin(u*7))
                r=size*(.58+i*.147+.073*pulse(f))*s
                return center+Y*(.047-i*.019),tilt(spin,.18*sin(u*tau+i),.23*cos(u*tau*.84-i)),r
            self.key('Orrery_%02d'%i,turn)
            for j in range(6):
                a=tau*j/6
                self.arc(.975,0,a+.021,a+.94,.053,LIGHT[(i+2)%5],20,.88)
                self.arc(1.035,0,a+.05,a+.87,.018,HOT,18,.51)
                for m in range(4):
                    v=a+.16*m+.16
                    self.prism(radial(v)*1.102,radial(v)*(.023 if m else .060),
                               theta(v)*(.013 if m else .027),.014*Y,GOLD)
        # A white-gold crease unfolds, then the opening tears apart. The slits
        # have two bevel widths and a slight corkscrew in depth.
        for j in range(3 if big else 2):
            def open_seam(f):
                dt=f-at-4*j
                if dt<0 or dt>=22:return OFF
                open0=spread(dt/5)*(1-smooth((dt-4)/18))
                return center-Y*(.14+dt*.014),tilt(.48+j*1.107-.17*open0,.22,.19),(open0*size,open0*size,size*spread((dt+1)/6)*(1-smooth((dt-12)/10)))
            self.key('Slash_%02d'%j,open_seam)
            prev=None
            for k in range(21):
                t=k/20
                h=sin(pi*t)**.65
                v=V((rng.uniform(-.073,.073)*h,-.027*cos(9*t),t*2.86-1.43))
                row=[self.v(v+X*(w*h)+Y*d) for w,d in [(-.092,0),(-.03,-.023),(.025,-.027),(.11,0)]]
                if prev:
                    for n,m in enumerate((IRIS,HOT,FUCHSIA if j%2 else MINT)):
                        self.face([prev[n],row[n],row[n+1],prev[n+1]],m)
                prev=row
        # The ripples follow the positions of the *actual* echo samples.
        # The weak final ones dissolve into pinpricks instead of flashing.
        delays=[0]+[f for f in self.taps if f>=at]
        for i,t0 in enumerate(delays):
            duration=min(self.n-t0-1,(55 if big else 30)+i*2)
            def ring(f):
                age=f-t0
                if age<0 or age>=duration:return OFF
                t=age/duration
                radius=size*(.21+spread(t*.97)*(1.73-.056*i))
                if i==0:radius*=.60
                r=radius*(1-.075*max(0.,i-6))
                scale=max(.0001,(1-smooth((t-.74)/.26)))
                # The last quarter turns edge-on and retreats to a smaller orbit.
                d=self.depth if i else self.depth*.19
                d+=(.41 if i else self.depth*.54)*t
                a=(.08 if i%2 else -.08)+i*.32+t*(1.41 if i%2 else -1.66)
                return V((.068*sin(i)*t,d,0)),tilt(a,.28*sin(4*t+i),(.20+.05*i)*cos(t*2.2+i)),(r*scale,r*scale,r*scale)
            self.key('Echo_%02d'%i,ring)
            ksize=.89**i
            n=7 if i<5 else 4
            for k in range(n):
                a=k*tau/n
                w=(.82-.025*i)*tau/n
                col=(IRIS,MINT,FUCHSIA,GOLD)[i%4] if i<6 else (DIM,IRIS)[i%2]
                self.arc(1.,0,a,a+w,.032*ksize,col,15,1.,.026)
                if i<5:self.arc(.949,.011,a+.07,a+w*.89,.008*ksize,HOT,13,.8)
                if i<7:
                    s=.072*ksize
                    self.prism(radial(a)*1.02,radial(a)*s,theta(a)*s*.33,Y*.016,col)
        self.count['echo_rings']=len(delays)
        # Light races along folded radial lines just behind the scattered paper.
        for i in range(3):
            def darts(f):
                t=(f-at-4*i)/(32 if big else 21)
                if not 0<=t<1:return OFF
                s=size*(.25+1.46*spread(t))*(1-smooth((t-.47)/.53))
                return center+Y*(i*.06+.12*t),tilt(.77*i+.22*t,.12*i,.15*sin(7*t)),s
            self.key('Sunburst_%02d'%i,darts)
            for j in range(17):
                a=j*tau/17+rng.uniform(-.104,.104)
                h=rng.uniform(.035,.34)
                self.prism(radial(a)*(.52+h*1.95)+Y*rng.uniform(-.18,.18),theta(a)*rng.uniform(.004,.019),radial(a)*h,Y*.022,LIGHT[(j+i)%5])
        # A family of paper plumes. Individual packets start along the radius,
        # gain spin, and fall through drag, a lateral vortex and a soft floor.
        number=51 if big else 31
        for i in range(number):
            wave=i%3
            travel=self.depth
            t0=at+(0,8,18)[wave] if big else at+3*wave
            t0+=rng.randint(-2,3)
            life=min(self.n-t0-2,int(rng.uniform(152,290) if big else rng.uniform(44,97)))
            ang0=i*2.39996+rng.uniform(-.099,.099)
            spin=rng.uniform(7.,13.)*(-1 if i%2 else 1)
            width=rng.uniform(1.29,2.71)*size
            depth=rng.uniform(-1.67,1.47)*size
            lift=rng.uniform(.26,.95)*size
            damping=rng.uniform(.15,.40) if big else rng.uniform(.09,.26)
            sway=rng.uniform(1.9,4.6)
            floor_z=(-1.37 if big else -1.23)-travel*.07
            def flight(f):
                age=f-t0
                if age<0 or age>=life:return OFF
                u=age/60.
                v=age/life
                expand=1-exp(-u/damping)
                # Terminal fall velocity and an integrated deceleration path.
                sag=(1.11 if big else 1.39)*(u-.47*(1-exp(-u/.47)))
                angle=ang0+(.43 if wave else -.66)*expand+.12*sin(u*1.73+ang0)
                w=.081+width*expand
                pos=radial(angle)*w+Y*(travel+depth*expand)
                pos+=Z*(lift*expand-sag+.10*sin(5*u+ang0)*expand)
                pos+=X*(.21*sin(u*sway+ang0)*expand+.06*cos(angle+u*5))
                pos.y+=.25*sin(u*3.3+i)*expand
                settle=smooth((floor_z+.35-pos.z)/.40)
                pos.z=max(floor_z,pos.z)
                roll=spin*(u*.32+.41*expand)
                rot=tilt(ang0+roll,.73*sin(u*4.47+i)+roll*.63,.41*cos(4*u+ang0)+roll*.42)
                rot=rot.slerp(Q(X,pi*.5)@Q(Y,ang0),settle)
                scale=(.34+.66*spread(age/7))*(1-smooth((v-.71)/.29))*(1-.72*settle)
                return pos,rot,scale
            self.key('Shower_%02d'%i,flight)
            r=1. if big else .76
            for j in range(11 if big else 7):
                w=r*rng.uniform(.022,.066)
                h=w*rng.uniform(.58,1.94)
                p=V(tuple(r*rng.uniform(-.188,.188) for k in range(3)))
                self.chip(p,w,h,tilt(i*.9+j,j*.74,ang0+j*1.3),rng.choice(JAM),j==5)
            if i%2==0:
                self.prism(O,.019*X,.024*Y,.062*Z,LIGHT[i%5])
                self.prism(O,.048*X,.015*Y,.014*Z,FOIL)
        self.count['packets']=number

    def create(self):
        self.seed()
        self.streamers()
        self.fly()
        self.bloom()
        return self

    def assemble(self,scene):
        label='Spiral / '+self.name
        group=bpy.data.collections.new(label)
        scene.collection.children.link(group)
        armature=bpy.data.armatures.new(label)
        rig=bpy.data.objects.new(self.name+'Rig',armature)
        group.objects.link(rig)
        armature.display_type='STICK'
        bpy.context.view_layer.objects.active=rig
        rig.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        for name in self.track:
            bone=armature.edit_bones.new(name)
            bone.head=O
            bone.tail=Y*.1
            bone.roll=0.
            bone.use_deform=True
        bpy.ops.object.mode_set(mode='OBJECT')
        sets={}
        for name in self.track:
            section=name.split('_')[0]
            if section not in sets:sets[section]=armature.collections.new(section)
            sets[section].assign(armature.bones[name])
            rig.pose.bones[name].rotation_mode='QUATERNION'

        me=bpy.data.meshes.new(label)
        me.from_pydata(self.pts,[],self.faces)
        materials=[]
        for index in range(len(names)):
            m=bpy.data.materials.new(self.name+' | '+names[index])
            if m.node_tree is None:m.use_nodes=True
            m.use_backface_culling=False
            m.diffuse_color=colour(colors[index])
            nd=m.node_tree
            bs=nd.nodes.get('Principled BSDF')
            bs.inputs['Metallic'].default_value=.41 if index==FOIL else .045
            bs.inputs['Roughness'].default_value=.31 if index==FOIL else .46
            vc=nd.nodes.new('ShaderNodeVertexColor')
            vc.layer_name='Livery'
            vc.location=(bs.location.x-240,bs.location.y)
            nd.links.new(vc.outputs['Color'],bs.inputs['Base Color'])
            if intensity[index]:
                bs.inputs['Emission Color'].default_value=colour(colors[index])
                bs.inputs['Emission Strength'].default_value=intensity[index]
            materials.append(m)
            me.materials.append(m)
        for face,idx in zip(self.faces,self.indices):
            for vi in face:
                if self.rgb[vi]==(1.,1.,1.,1.):self.rgb[vi]=colour(colors[idx])
        me.polygons.foreach_set('material_index',self.indices)
        attr=me.color_attributes.new(name='Livery',type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set('color',[c for rgba in self.rgb for c in rgba])
        me.color_attributes.active_color=attr
        me.update()
        ob=bpy.data.objects.new(self.name+'Paper',me)
        group.objects.link(ob)
        ob.parent=rig
        batches=defaultdict(list)
        groups={n:ob.vertex_groups.new(name=n) for n in self.track}
        for i,weights in enumerate(self.weights):
            for b,w in weights:batches[(b,w)].append(i)
        for (b,w),ids in batches.items():groups[b].add(ids,w,'REPLACE')
        md=ob.modifiers.new('Folded ribbon and paper rig','ARMATURE')
        md.object=rig
        md.use_vertex_groups=True
        action=bpy.data.actions.new(self.name)
        action.use_fake_user=True
        slot=action.slots.new('OBJECT',rig.name)
        layer=action.layers.new('Flight')
        curves=layer.strips.new(type='KEYFRAME').channelbags.new(slot)
        for name,vals in self.track.items():
            for i,prop in enumerate(['location','rotation_quaternion','scale']):
                draw_curves(curves,name,prop,[v[i] for v in vals])
        action.use_frame_range=True
        action.frame_start=0
        action.frame_end=self.n
        action.pose_markers.new('Rift unfolds').frame=self.impact
        for i,t in enumerate(self.taps):
            action.pose_markers.new('Echo %02d'%(i+1)).frame=t
        anim=rig.animation_data_create()
        track=anim.nla_tracks.new()
        track.name=self.name
        strip=track.strips.new(self.name,0,action)
        strip.action_slot=slot
        strip.extrapolation='NOTHING'
        rig['duration_frames']=self.n
        rig['impact_frame']=self.impact
        rig['depth']=self.depth
        return rig,ob,action

def draw_curves(channels,name,prop,values):
    if prop=='rotation_quaternion':
        for i in range(1,len(values)):
            if sum(x*y for x,y in zip(values[i-1],values[i]))<0:
                values[i]=tuple(-x for x in values[i])
    keep=[0]
    for i in range(1,len(values)-1):
        if any(abs(a-b)>1e-7 or abs(b-c)>1e-7 for a,b,c in zip(values[i-1],values[i],values[i+1])):
            keep.append(i)
    keep.append(len(values)-1)
    for j in range(len(values[0])):
        curve=channels.fcurves.new('pose.bones["'+name+'"].'+prop,index=j,group_name=name)
        curve.keyframe_points.add(len(keep))
        curve.keyframe_points.foreach_set('co',[v for i in keep for v in (i,values[i][j])])
        for pt in curve.keyframe_points:pt.interpolation='LINEAR'
        curve.update()

def export(art,name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.render.fps=FPS
    scene.render.fps_base=1.
    scene.frame_start=0
    scene.frame_end=art.n
    art.assemble(scene)
    scene.frame_set(0)
    out=OUT/name
    bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',export_yup=True,
        export_materials='EXPORT',export_vertex_color='ACTIVE',export_all_vertex_colors=False,
        export_texcoords=False,export_normals=True,export_tangents=False,export_attributes=False,
        export_cameras=False,export_lights=False,export_extras=True,
        export_animations=True,export_animation_mode='ACTIONS',export_merge_animation='ACTION',
        export_anim_single_armature=True,export_force_sampling=True,export_frame_range=False,
        export_frame_step=1,export_anim_slide_to_zero=True,export_optimize_animation_size=True,
        export_optimize_animation_keep_anim_armature=True,export_reset_pose_bones=True,
        export_skins=True,export_rest_position_armature=True,export_morph=False,
        export_leaf_bone=False,export_apply=False,export_def_bones=False,
        export_armature_object_remove=False,export_hierarchy_flatten_bones=False,
        export_use_gltfpack=False,export_draco_mesh_compression_enable=False)
    raw=out.read_bytes()
    doc=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
    a,=doc['animations']
    times=[doc['accessors'][ch['input']] for ch in a['samplers']]
    assert a['name']==art.name and abs(max(s['max'][0] for s in times)*FPS-art.n)<1e-4
    assert len(set((c['target']['node'],c['target']['path']) for c in a['channels']))==len(a['channels'])
    sub=[p for m in doc['meshes'] for p in m['primitives']]
    return dict(name=art.name,file=name,sha256=hashlib.sha256(raw).hexdigest(),
                frames=art.n,fps=FPS,impact=art.impact,echoes=art.taps,
                art=dict(art.count),joints=len(doc['skins'][0]['joints']),
                triangles=sum(doc['accessors'][p['indices']]['count']//3 for p in sub),
                primitives=len(sub),bytes=len(raw))

def prepare():
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    source=bpy.data.objects['StageRig']
    origin=bpy.data.objects['PaperOrigin']
    scene=bpy.context.scene
    starts=[(135,0),(173,.94),(211,-.67),(498,0)]
    for i,(start,roll) in enumerate(starts):
        scene.frame_set(start)
        target=origin.evaluated_get(bpy.context.evaluated_depsgraph_get()).matrix_world.copy()
        if i in (0,3):
            art=Art(i==3).create()
            rig,ob,action=art.assemble(scene)
            if i==0:small=(rig,ob,action)
        else:
            r,o,action=small
            rig=r.copy()
            rig.data=r.data
            rig.animation_data_clear()
            ob=o.copy()
            ob.parent=rig
            ob.modifiers[0].object=rig
            r.users_collection[0].objects.link(rig)
            r.users_collection[0].objects.link(ob)
            track=rig.animation_data_create().nla_tracks.new()
            strip=track.strips.new(action.name,0,action)
            strip.action_slot=action.slots[0]
        track=rig.animation_data.nla_tracks[0]
        strip=track.strips[0]
        strip.frame_start=start
        strip.frame_end=start+action.frame_end
        strip.extrapolation='HOLD_FORWARD'
        strip.use_auto_blend=False
        strip.blend_in=strip.blend_out=0
        rig.rotation_mode='QUATERNION'
        rig.matrix_world=target @ Matrix.Rotation(-roll,4,'Y')
        # Outside the linked strip, hide the rest mesh, which is laid out at
        # the anchor for authoring. The end pose is already below pixel size.
        for frame,visible in [(0,False),(start-1,False),(start,True),(start+action.frame_end,True),(start+action.frame_end+1,False)]:
            ob.scale=scalar(1. if visible else .00001)
            ob.keyframe_insert(data_path='scale',frame=frame)
            ob.hide_render=not visible
            ob.keyframe_insert(data_path='hide_render',frame=frame)
        scene.timeline_markers.new('Open rift %d'%(i+1),frame=start+(26 if i==3 else 13))
        if i==3:
            for j,at in enumerate(art.taps):
                scene.timeline_markers.new('Echo %02d'%(j+1),frame=start+at)
    scene.camera=make_camera('01 | Confetti spiral',V((-6.9,2.73,1.65)),V((0,3.27,.73)),23)
    make_camera('02 | In the wake',V((-.54,-.82,.97)),V((0,5.96,.86)),20)
    make_camera('03 | Looking through',V((1.58,9.8,1.86)),V((0,5.74,.86)),26)
    scene.frame_set(432)
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            view=area.spaces.active
            view.region_3d.view_perspective='CAMERA'
            view.overlay.show_overlays=False
            view.shading.color_type='VERTEX'
    bpy.data.texts.new('Curtain shots | authoring.py').write(Path(__file__).read_text(encoding='utf8'))
    bpy.data.texts.new('Curtain shots | timing').write(
        'Press Space at frame 432. The paper spiral opens at 498 and the distant eclipse at 524.\n'
        'Use the timeline markers for the 12 musical echoes. The three shorter shots start at 135, 173 and 211.\n'
        'The two Rift actions are independent of the six poses in StageRig. They can overlap in time.\n')
    bpy.context.view_layer.objects.active=source
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Curtain Call - Shots.blend'),
                               compress=True,relative_remap=False,copy=True)

def make_camera(name,p,at,mm):
    cam=bpy.data.cameras.new(name)
    cam.lens=mm
    cam.clip_start=.025
    cam.clip_end=200.
    cam.sensor_width=36.
    obj=bpy.data.objects.new(name,cam)
    bpy.context.scene.collection.objects.link(obj)
    obj.location=p
    obj.rotation_euler=(at-p).to_track_quat('-Z','Y').to_euler()
    return obj

def main():
    result=[]
    for large,file in [(False,'rift_burst.glb'),(True,'rift_finale.glb')]:
        art=Art(large).create()
        info=export(art,file)
        result.append(info)
        print("PAPER CUE",json.dumps(info),flush=True)
    (OUT/"shots.json").write_text(json.dumps(result,indent=2)+'\n',encoding="utf8")
    bpy.ops.wm.open_mainfile(filepath=str(OUT/'Curtain Call.blend'),load_ui=False,use_scripts=False)
    prepare()

if __name__=='__main__':main()

