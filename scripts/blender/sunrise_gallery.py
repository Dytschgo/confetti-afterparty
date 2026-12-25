"""Side gallery for the Sunrise Ballroom. Built with contract_halls.py.
Frames, crests, picture lamps, sconces and chandeliers are in polish_hotel.py.
Use hall's mutable basis and material batches so there is no extra draw per detail.
"""
from math import pi, sin, cos, tau


def gallery(h):
    slab, spar, arc, basis = h.slab, h.spar, h.arc, h.basis
    basis()
    # Finish floor at the 13 m return. A burgundy runner joins both thresholds.
    slab("iron",(16.25,-.088,0),(6.5,.10,21.4))
    for i in range(7):
        for j in range(22):
            x=13+(i+.5)*6.50/7
            z=(j-10.5)*.96
            slab("white" if (i+j)%2==0 else "metal",(x,-.02,z),(.922,.04,.954))
    slab("velvet",(16.25,.0006,0),(2.78,.0012,19.85))
    for side in (-1,1):
        slab("velvet",(13.605,.0006,side*8.78),(2.51,.0012,2.29))
        for dx in (1.262,1.322):
            slab("metal",(16.25+side*dx,.0015,0),(.026,.0011,19.72))
        for z in (7.73,9.83):
            slab("metal",(13.594,.0015,side*z),(2.49,.0011,.038))
        for x in (12.41,12.78,13.15):
            slab("glow",(x,.0016,side*8.78),(.064,.0014,1.92))
    for j in range(-8,9):
        for side in (-1,1):
            u=16.25+side*1.19
            vs=[(u+.054*cos(i*pi/2),.00222,j*.877+.093*sin(i*pi/2)) for i in range(4)]
            h.add("metal",vs,[(3,2,1,0)])
    # A clerestory above the eaves keeps the original ballroom tracery visible.
    slab("iron",(16.25,7.46,0),(6.56,.216,21.45))
    for side in (-1,1):
        slab("panel",(16.25+side*3.065,7.22,0),(.302,.314,21.38))
        slab("glow",(16.25+side*2.944,7.055,0),(.054,.043,21.12))
    for z in (-9.82,-6.55,-3.275,0,3.275,6.55,9.82):
        slab("metal",(16.25,7.292,z),(6.48,.136,.178),.026)
    for s in (-1,1):
        # Each terminal window opens toward the skyline above a continuous rail.
        basis(0 if s<0 else pi,(16.25,0,10.58*s))
        slab("panel",(0,.505,-.056),(6.5,1.01,.16))
        for y in (.108,.875,1.03,6.92,7.19):
            slab("metal",(0,y,.035),(6.5,.064,.166))
        for x in (-3.133,0,3.133):
            slab("iron",(x,3.7,.022),(.214,7.40,.22))
            slab("metal",(x,3.70,.165),(.042,7.27,.067))
        for sign in (-1,1):
            x=1.57*sign
            for r,m,w in ((1.48,"iron",.087),(1.335,"metal",.023)):
                arc(m,(x,5.20,0),r,w,0,pi,count=24)
            slab("metal",(x,5.20,.026),(3.14,.068,.067))
            for i in range(1,6):
                t=i*pi/6
                spar("metal",(x,5.20,0),(x+1.336*cos(t),5.2+1.336*sin(t),0),.019,6)
            h.gem("glow",(x,5.20,.026),.109)
        # Cross-hall returns define three real rooms around an aligned view.
        basis(0,(16.25,0,s*3.275))
        for side in (-1,1):
            x=side*2.39
            slab("panel",(x,3.678,0),(1.586,7.356,.284))
            post=side*1.748
            slab("iron",(post,3.615,0),(.305,7.23,.392),.04)
            for y in (.17,.33,3.46,3.54,6.94,7.08):
                slab("metal",(post,y,0),(.36,.053,.436),.016)
            for face in (-1,1):
                d=.216*face
                for dx in (-.08,.08):
                    spar("metal",(post+dx,.354,d),(post+dx,3.444,d),.018)
                slab("iron",(x,1.84,.153*face),(.89,2.99,.055),.021)
                slab("velvet",(x,1.84,.19*face),(.796,2.886,.043))
        slab("panel",(0,6.292,0),(3.20,2.117,.28))
        for i in range(24):
            a,b=i*pi/24,(i+1)*pi/24
            u,v=1.60*cos(a),1.60*cos(b)
            y,k=3.64+1.60*sin(a),3.64+1.60*sin(b)
            for f in (-.14,.14):
                p=[(v,k,f),(u,y,f),(u,5.24,f),(v,5.24,f)]
                if i==11: p.pop(3)
                if i==12: p.pop(2)
                h.add("panel",p,[tuple(range(len(p))) if f>0 else tuple(reversed(range(len(p))))])
            h.quad("iron",(u,y,.14),(v,k,.14),(v,k,-.14),(u,y,-.14))
        for d in (-.145,.145):
            arc("metal",(0,3.64,d),1.608,.084,0,pi,count=32)
            arc("glow",(0,3.64,d),1.737,.028,0,pi,count=32)
            for i in range(13):
                a=(i+.5)*pi/13
                r=1.90+.30*(1-abs(cos(a)))
                spar("metal",(1.8*cos(a),3.64+1.8*sin(a),d),(r*cos(a),3.64+r*sin(a),d),.028,6)
            h.gem("glow",(0,6.32,d),.228,1.5)

    # Art plane at depth .26 m. Clear aperture 2.212 m. The dark inset
    # extends 12 mm behind the art to avoid coincident triangles at any FOV.
    basis(-pi/2,(19.50,0,0))
    slab("iron",(0,3.69,-.092),(21.32,7.38,.184))
    for z in (-6.55,0,6.55):
        slab("panel",(z,3.53,.015),(6.26,7.06,.03))
        slab("velvet",(z,2.77,.056),(3.98,5.04,.052),.02)
        for side in (-1,1):
            for dx in (1.978,2.072):
                slab("metal",(z+dx*side,2.77,.088),(.028,5.03,.026))
            x=z+2.589*side
            slab("iron",(x,3.56,.098),(.569,7.12,.166),.066)
            for dx in (-.191,0,.191):
                slab("metal",(x+dx,3.56,.194),(.043,6.95,.046))
        slab("iron",(z,2.05,.164),(2.6,2.6,.168),.064)
        for i in range(1+round((z+6.55)/6.55)):
            slab("iron",(z-.106*(z+6.55)/6.55+i*.212,.5,.17),(.029,.108,.022))
    basis()
