"""Aurora's static, faceted window forest. Coordinates are Y-up, local +Z inward.

Called by contract_halls.landscape once per wall. No lamp, transparency, shader,
animation or new node. Each bough is a closed volume with one continuous mantle,
not a smaller second tree pushed through the first.
"""
from math import cos, pi, sin, tau
from random import Random

# Longitudinal position, distance from centre, height from the snow.
# Hand-place groves rather than spacing trunks on a grid. Valleys expose
# the peaks and the lower edge of the shifting aurora above the side lights.
# The maximum corner extent keeps adjacent walls' plantings independent.
BANKS = (
    # North, behind the organ pipes. Leave the central chord clear.
    ((-12, 16.3, 4.9), (-9.4, 15.9, 6.0), (-7.2, 17.1, 3.0),
     (-4.9, 16.2, 4.2), (4.3, 16.8, 3.6), (8.0, 16.0, 5.2),
     (10.1, 17.1, 2.9), (12.4, 15.8, 4.6)),
    # West. A small observatory in the gap left of the glass mullion.
    ((-12.1, 16.5, 4.8), (-9.5, 15.8, 5.4), (-7.4, 17.0, 3.5),
     (-5.9, 15.6, 4.1), (-1.2, 17.1, 2.9), (1.7, 16.2, 5.5),
     (3.8, 17.2, 2.7), (7.4, 16.0, 4.8), (9.7, 17.0, 3.4),
     (12.1, 15.6, 5.6)),
    # South. Keep the warm shelf entrance and its brass arch readable.
    ((-12.0, 16.2, 5.3), (-9.8, 17.1, 3.1), (-7.8, 15.6, 4.8),
     (-1.2, 16.2, 4.7), (1.1, 17.0, 3.2), (4.1, 15.8, 5.5),
     (8.8, 16.2, 5.8), (11.4, 16.7, 4.1)),
    # East, from the opposite aisle and beside the rail.
    ((-12.2, 16.2, 4.2), (-9.4, 15.9, 5.4), (-7.1, 17.1, 3.5),
     (-4.7, 16.1, 4.9), (-2.6, 17.1, 3.1), (1.5, 15.8, 4.6),
     (3.9, 16.2, 5.6), (7.5, 17.0, 3.1), (9.3, 15.7, 5.2),
     (12.2, 16.6, 4.0)),
)


def _drift(hall, x, z, width, depth, crown):
    # The fluted oval runs below the original -1.20 m horizon skirt. A small
    # flat plateau supports the tripod or trunk. Reverse winding on +Y caps.
    rings = []
    for scale, height in ((1.0, -1.24), (.81, crown-.23), (.56, crown)):
        rings.append([(x+scale*width*cos(i*tau/9), height,
                       z+scale*depth*sin(i*tau/9)) for i in range(9)])
    for finish, lower, upper in zip(("panel", "rime"), rings, rings[1:]):
        hall.add(finish, lower+upper, [(i, i+9, 9+(i+1)%9, (i+1)%9) for i in range(9)])
    hall.add("snow", rings[2], [tuple(reversed(range(9)))])


def _bough(hall, rng, root, angle, length, width, fall, sun, frost):
    # A split-sided, six-facet cross-section. Follow the loaded branch down
    # and lift just the last needle tips. Rotate in the local XZ plane.
    a, b = cos(angle), sin(angle)
    curl = rng.uniform(-.19, .19)
    def point(u, y, v):
        across = width*(v + curl*u*u)
        return (root[0]+a*length*u-b*across,
                root[1]+width*y-fall*u,
                root[2]+b*length*u+a*across)

    # Top ridge, lee lip, flared needles, keel, windward needles and snow lip.
    # One side catches the reflected gold of the ballroom, the other ice.
    coat = rng.uniform(.44, .86)
    cross = ((-.18, coat), (.75, .22), (1, -.22), (.05, -.58),
             (-1, -.31), (-.82, .19))
    ring = [point(u, lift+scale*y, scale*v) for u, scale, lift in
            ((.39, 1, .13), (.82, .59, -.13)) for v, y in cross]
    vertices = [*ring, root, point(1, -.05, 0)]
    for i, finish in enumerate((sun, "rime", "foliage", "iron", "foliage", "snow")):
        j = (i+1)%6
        # Ring order is positive round the outward growth axis.
        hall.add(finish, [vertices[k] for k in (12,i,j,i+6,j+6,13)],
                 [(0,2,1),(1,2,4),(1,4,3),(3,4,5)])
    if frost:
        # Small frozen teardrop hangs from the lip, its top inside the bough.
        x, y, z = point(.82, -.13, .26)
        hall.spar("rime", (x,y,z), (x+.014,y-width*rng.uniform(.93,1.44),z),
                  .106*width, 4, .006)


def _spruce(hall, rng, x, depth, h, wind):
    z = -depth
    ground = rng.uniform(-.86, -.54)
    _drift(hall, x, z, .27*h, min(.215*h, 17.95-depth), ground)
    lean = rng.uniform(.007,.038)*wind
    def trunk(u):
        return (x+lean*u*h, ground+u*h, z)
    hall.spar("iron", trunk(-.04), trunk(.946), .029*h, 6, .008*h)
    small = h < 3.9
    counts = (5,4,3) if small else (7,6,5,4)
    phase = rng.random()*tau
    girth = rng.uniform(.194,.238)
    for tier, count in enumerate(counts):
        phase += rng.uniform(.57,.94)
        t = tier/(len(counts)-1)
        for n in range(count):
            angle = phase + tau*n/count + rng.uniform(-.13,.13)
            length = h*girth*(1-.54*t)*rng.uniform(.84,1.08)
            fall = h*(.142-.057*t)*rng.uniform(.75,1.28)
            u = .35+.54*t+rng.uniform(-.031,.031)
            # A few isolated warm snow planes on inward-facing tips. Ivory
            # is the existing porcelain, never a high-luminance Lens material.
            sun = "white" if sin(angle)>.46 and rng.random()<.44 else "snow"
            if sin(angle)<-.35 or small:
                sun = "rime"
            _bough(hall, rng, trunk(u), angle, length, length*(.34+.075*t),
                   fall, sun, not small and n==tier%count)
    # Compact, bent top shoot. Keep the terminal snow cap much shorter
    # than the open whorls so it cannot echo the mountain profile.
    hall.spar("foliage", trunk(.81), trunk(.949), .046*h, 5, .025*h)
    hall.spar("snow", trunk(.949), (trunk(1)[0]+.023*h*wind,ground+h,z),
              .025*h, 5, .004*h)


def _stargazer(hall):
    # A guest left a brass refractor trained on the northern lights.
    # West local x is world -Z. Frame the glass from the middle of the aisle.
    x, z = -3.38, -16.1
    _drift(hall, x, z, 1.69, 1.52, -.39)
    y = 1.83
    for i in range(3):
        a = i*tau/3+.43
        foot = (x+.69*cos(a), -.41, z+.69*sin(a))
        head = (x+.10*cos(a), y, z+.10*sin(a))
        hall.spar("iron",foot,head,.052,6,.085)
        hall.spar("metal",foot,(foot[0],-.25,foot[2]),.071,6,.061)
    hall.spar("metal",(x,y-.13,z),(x,y+.17,z),.216,10)
    hall.spar("iron",(x,y+.15,z),(x,y+.44,z),.115)
    # Axis rises ~30 degrees and turns back toward the hall slightly.
    def p(u):
        return (x+.83*u,y+.48+.51*u,z+.24*u)
    for lo, hi, radius, finish in (
        (-1.04,-.75,.082,"iron"),(-1.07,-1,.106,"metal"),
        (-.78,.88,.173,"panel"),(-.80,-.67,.195,"metal"),
        (-.12,.12,.194,"metal"),(.57,.62,.188,"metal"),
        (.81,1.06,.222,"metal"),(1.06,1.074,.191,"snow")):
        hall.spar(finish,p(lo),p(hi),radius,10)
    hall.spar("iron",(x,y+.35,z+.05),(x,y+.35,z+.29),.109)
    hall.spar("metal",(x,y+.35,z+.255),(x,y+.35,z+.32),.136,10)


def grove(hall, side):
    # No use of the hall's Random instance. Preserve mountain and star positions.
    if side == 0:
        hall.mats["snow"] = hall.material("Moonlit powder","a4d4f0",.01,.77,.32)
        hall.mats["rime"] = hall.material("Ice shelf","678dbd",.02,.67,.27)
    rng = Random(9731+side)
    for tree in BANKS[side]:
        _spruce(hall, rng, *tree, (1,-1,-1,1)[side])
    if side == 1:
        _stargazer(hall)
