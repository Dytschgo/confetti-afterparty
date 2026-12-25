"""Midnight Express fixed works. Caller has already selected each facade's basis.

Coordinates are metres, +Z towards the passenger. Reuse the six existing
platform finishes. In particular never use the animated paving shader here.
Run this file alone under ordinary Python to count faces without Blender.
"""
from math import pi, sin, cos


def _vault(h, center, detail):
    # A true perforated span. A broad blue-green spandrel in front, soffit
    # to the rear. From the glass the lower opening frames the purple street.
    count = 8 if detail else 4
    ring = []
    for i in range(count + 1):
        a = pi * i / count
        ring.append((center - 1.66*cos(a), -1.68 + .76*sin(a)))
    for (x,y),(u,v) in zip(ring,ring[1:]):
        # Front, back, and underside. Top and ends seat into cap and piers.
        h.quad("panel",(x,y,-2.33),(u,v,-2.33),(u,-.82,-2.33),(x,-.82,-2.33))
        h.quad("iron",(u,v,-5.67),(x,y,-5.67),(x,-.82,-5.67),(u,-.82,-5.67))
        h.quad("iron",(x,y,-5.67),(u,v,-5.67),(u,v,-2.33),(x,y,-2.33))
        if detail:
            h.quad("metal",(x,y,-2.318),(u,v,-2.318),(u,v+.044,-2.318),(x,y+.044,-2.318))
    if detail:
        h.quad("metal",(center-.072,-.93,-2.30),(center+.072,-.93,-2.30),
               (center+.14,-.822,-2.30),(center-.14,-.822,-2.30))


def _seat(h, x, z):
    # Folded brass rail chair. Open bottom sits on the sleeper. Clip ends
    # rise only to -.391, well below the lowest moving wheel at -.310.
    for side in (-1,1):
        a,b,c = z+side*.057,z+side*.136,z+side*.184
        left,right = x-side*.083,x+side*.083
        for u,y,v,w in [(a,-.391,b,-.391),(b,-.391,c,-.451)]:
            h.quad("metal",(left,y,u),(left,w,v),(right,w,v),(right,y,u))


def build(h, through):
    length = 39 if through else 12
    # Original rail profile, gauge, contact and extent unchanged.
    for z in (-4.95,-3.05):
        h.spar("metal",(-length,-.38,z),(length,-.38,z),.071)
    h.slab("iron",(0,-.715,-4),(2*length,.23,3.68))
    h.slab("panel",(0,-.659,-2.15),(2*length,.146,.084))
    h.slab("metal",(0,-.62,-2.10),(2*length,.032,.026))
    h.slab("panel",(0,-.635,-5.79),(2*length,.146,.14))
    for x in range(1-length,length):
        close = abs(x) <= 14
        # Cool cast-concrete ribs directly against rail undersides.
        h.slab("far",(x,-.5255,-4),(.268,.149,3.20))
        if close:
            for z in (-4.95,-3.05):
                _seat(h,x,z)
    # Pier spacing matches the existing six overhead standards at Â±2,6,10.
    end = 38 if through else 10
    for x in range(-end,end+1,4):
        h.slab("iron",(x,-1.447,-4),(.692,1.27,3.40))
        if abs(x) <= 14:
            h.slab("panel",(x,-1.848,-4),(.98,.32,3.68))
            h.slab("panel",(x,-.925,-4),(.914,.19,3.62))
            h.slab("metal",(x,-1.04,-2.208),(.765,.055,.105))
            # Cascading Deco flutes set into the facing.
            for k in (-1,0,1):
                height = .59 if k==0 else .41
                h.slab("panel",(x+.167*k,-1.064-height/2,-2.285),(.089,height,.082))
        if abs(x) <= 10:
            # Transfer canopy weight into the rear of the same bent, all
            # the way down to the existing y=-2 ground. No hanging posts.
            h.slab("iron",(x,-1.303,-6.86),(.405,1.40,2.51))
            h.slab("panel",(x,-1.868,-8),(.86,.29,.78))
            h.slab("panel",(x,-1.198,-8),(.493,1.086,.48))
            h.slab("metal",(x,-.723,-8),(.60,.111,.59))
            h.slab("iron",(x,-.622,-8),(.368,.114,.36))
            h.slab("panel",(x,-.461,-8),(.239,.236,.272))
            h.slab("metal",(x,-.358,-8),(.265,.062,.294))
            # Amber porcelain insert recessed below the post foot.
            h.slab("white",(x,-.988,-7.75),(.087,.263,.047))
    for x in range(-end+2,end,4):
        _vault(h,x,abs(x)<=14)
    for side in (-1,1):
        # Close truncated end bays. The cross-lines terminate before the
        # through railway. Paired buffers make that deliberate.
        span=length-end-.34
        h.slab("iron",(side*(length-span/2),-1.446,-4),(span,1.26,3.32))
        if not through:
            x = side*(length-.12)
            h.slab("panel",(x,-.168,-4),(.24,.91,2.59))
            h.slab("metal",(x-side*.12,.046,-4),(.065,.116,2.62))
            for z in (-4.95,-3.05):
                h.spar("iron",(x,.046,z),(x-side*.267,.046,z),.149,8)
                h.spar("accent",(x-side*.268,.046,z),(x-side*.283,.046,z),.076,8)


if __name__ == "__main__":
    # Topology formulas mirror contract_halls slab without bevel and spar.
    class Count:
        n = 0
        finishes = set()
        def quad(self,m,*points):
            self.finishes.add(m)
            self.n += 2
        def spar(self,m,a,b,r,sides=8):
            self.finishes.add(m)
            self.n += sides*4-4
        def slab(self,m,at,d):
            self.finishes.add(m)
            assert min(d)>0
            self.n += 12
    q=Count()
    for track in (True, True, False, False):
        build(q,track)
    prior=8*28+(2*76+2*23)*12
    print("tracks",q.n,"previous",prior,"delta",q.n-prior,"finishes",sorted(q.finishes))
    assert q.finishes == {"iron","panel","metal","white","accent","far"} and q.n-prior < 12500
