"""The Wake-Up Call and its counterweight. Y-up metres, +Z toward the hotel.

All faces join the existing hall batches. The only new surface is warm brass.
Geometry is independent of Blender so the sightline audit can use the same data.
"""
from math import cos, sin, tau, sqrt


def _unit(v):
    norm = sqrt(sum(k*k for k in v))
    return tuple(k/norm for k in v)


def _cross(a, b):
    x, y, z = a
    u, v, w = b
    return y*w-z*v, z*u-x*w, x*v-y*u


class _Rig:
    def __init__(self, add, center, normal, roll):
        self.add = add
        self.center = center
        self.n = _unit(normal)
        u = _unit(_cross((0, 1, 0), self.n))
        v = _cross(self.n, u)
        self.u = tuple(x*cos(roll) + y*sin(roll) for x, y in zip(u, v))
        self.v = _cross(self.n, self.u)

    def part(self, finish, points, faces):
        basis = tuple(zip(self.center, self.u, self.v, self.n))
        self.add(finish, [tuple(c+x*u+y*v+z*n for c,u,v,n in basis)
                          for x,y,z in points], faces)

    def shaft(self, finish, a, b, r, sides=6, tip=None):
        axis = _unit(tuple(y-x for x,y in zip(a,b)))
        u = _unit(_cross(axis, (0,1,0) if abs(axis[1]) < .9 else (1,0,0)))
        v = _cross(axis, u)
        vertices = []
        for center, radius in ((a, r), (b, tip if tip is not None else r)):
            for i in range(sides):
                t = i*tau/sides
                vertices.append(tuple(c+radius*(x*cos(t)+y*sin(t))
                                      for c,x,y in zip(center, u, v)))
        self.part(finish, vertices, _shell(sides))

    def box(self, finish, x, y, z, w, h, d):
        self.part(finish, [(x+i*w/2, y+j*h/2, z+k*d/2) for k in (-1,1)
                           for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))], _shell(4))

    def dial(self, finish, z0, z1, r, sides=16, tip=None):
        self.shaft(finish, (0,0,z0), (0,0,z1), r, sides, tip)

    def wings(self, start, length, height):
        # Opposed pivot pins pass through the bus, brass collars and wing roots.
        root = start + .31
        self.shaft("metal", (-root-.13,0,0), (root+.13,0,0), .084)
        for side in (-1,1):
            self.shaft("brass", (side*start,0,0), (side*(root+.04),0,0), .157, 8)
            self.shaft("iron", (side*(start+.10),0,0), (side*(start+.18),0,0), .177)
            x = side*(root + length/2)
            self.box("white", x,0,0, length,height,.124)
            # A single raised blue cell plate with a silver bus and two dividers.
            self.box("ice", x,0,.064, length-.14,height-.14,.036)
            self.box("metal", x,0,.086, length-.12,.055,.022)
            for i in (-1,1):
                self.box("white", x+i*length/6,0,.091, .045,height-.12,.03)


def _shell(n):
    sides = [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return sides+[tuple(reversed(range(n))),tuple(range(n,2*n))]


def _clock(rig):
    # A brass observatory with a hotel wake-up dial and two flared receiver bells.
    rig.wings(.87, 2.24, 1.34)
    rig.dial("panel", -.96,.15,.72, 12, .985)
    rig.dial("brass", -.84,-.65,.81, 12)
    rig.dial("brass", .09,.39,1.03, 20, .96)
    rig.dial("iron", .38,.42,.834, 20)
    rig.dial("panel", .413,.438,.716)
    for i in range(12):
        t = tau*i/12
        k = .086 if i%3 == 0 else .051
        rig.box("white" if i%3 else "brass", .746*cos(t), .746*sin(t), .453, k,k,.08)
    rig.shaft("white", (0,0,.459), (-.398,.265,.459), .057)
    rig.shaft("glow", (0,0,.489), (.506,.333,.489), .042)
    rig.dial("brass", .426,.584,.127, 8)
    for s in (-1,1):
        rig.shaft("metal", (s*.38,.64,0), (s*.62,1.13,0), .068)
        rig.shaft("brass", (s*.55,.973,0), (s*.7,1.27,0), .392, 10, .16)
        rig.shaft("white", (s*.53,.93,0), (s*.563,.996,0), .405, 10)
        rig.shaft("accent", (s*.684,1.234,0), (s*.74,1.354,0), .096)
    # Underslung blue optical barrel.
    rig.shaft("metal", (0,-.77,0), (0,-1.29,0), .237, 8)
    rig.shaft("brass", (0,-1.25,0), (0,-1.42,0), .338, 8)
    rig.shaft("glow", (0,-1.395,0), (0,-1.495,0), .241, 8, .178)


def _plumb(rig):
    # Counter-tilted silhouette. The two taut lines are pinned to the winch
    # and the shoulder of a faceted sapphire instrument, clear of the windows.
    rig.wings(.48, 1.68, 1.02)
    rig.dial("panel", -.49,.30,.616, 10)
    rig.dial("brass", .275,.515,.554, 12, .47)
    rig.dial("ice", .488,.605,.35, 10, .21)
    rig.shaft("metal", (0,.37,0), (0,1.23,0), .059)
    rig.shaft("accent", (0,1.12,0), (0,1.33,0), .111)
    for s in (-1,1):
        rig.shaft("white", (s*.402,-.298,0), (s*.311,-2.93,0), .037, 5)
    rig.shaft("metal", (0,-2.54,0), (0,-3.11,0), .147, 8, .656)
    rig.shaft("brass", (0,-3.048,0), (0,-3.273,0), .702, 10)
    rig.shaft("ice", (0,-3.229,0), (0,-4.12,0), .614, 8, .1)
    rig.shaft("glow", (0,-4.074,0), (0,-4.235,0), .124)


def geometry(add):
    _clock(_Rig(add, (21,8.55,-8.6), (-1,-.24,.42), .23))
    _plumb(_Rig(add, (-27.2,14.4,-9.34), (1,-.36,.3), -.28))


def wake_up_call(hall):
    hall.basis()
    hall.mats["brass"] = hall.material("Clockwork brass", "efac4c", .41, .33, .34)
    geometry(hall.add)
