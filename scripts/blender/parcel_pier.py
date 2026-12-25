"""Packet House 101, south-east of the Ocean Terminal. All coordinates in metres."""


def packet_house(h):
    # Nest the registry between south pilasters from both the station and aisle.
    h.basis(center=(-.8, 0, 0))
    slab, spar = h.slab, h.spar

    # Planks, a painted rubbing strake and pairs of driven piles. The sea
    # is at -1.20 m. Keep the terminal's eastern mail cutter in open water.
    slab("iron", (10.85, -.08, 19.6), (12.5, .46, 3.7))
    slab("metal", (10.85, .17, 19.6), (12.64, .12, 3.82))
    slab("white", (10.85, -.105, 17.73), (12.48, .083, .06))
    for x in (4.95, 7.97, 10.95, 13.92, 16.74):
        for z in (17.70, 21.38):
            slab("iron", (x, -.55, z), (.39, 1.62, .4))
        slab("panel", (x, .36, 17.70), (.4, .25, .41))
        slab("white", (x, .51, 17.70), (.435, .096, .435))

    # Folded gull-wing canopy. The amber fascia separates porcelain from sky.
    def wing(x0, y0, x1, y1, z0, z1, thickness, finish):
        rim = [(x0, y0), (x1, y1), (x1, y1+thickness), (x0, y0+thickness)]
        vertices = [(x, y, z) for z in (z0, z1) for x, y in rim]
        h.add(finish, vertices, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4),
                                 (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])

    slab("panel", (12.5, 1.52, 20), (7.8, 2.60, 2.46))
    slab("iron", (12.5, 2.84, 19.71), (8.14, .155, 3.1))
    for a, b, c, d in ((8.05, 3.44, 12.5, 2.90), (12.5, 2.90, 16.95, 3.44)):
        wing(a, b, c, d, 18.22, 21.4, .19, "white")
        wing(a, b-.09, c, d-.09, 18.21, 18.37, .10, "metal")
    for x in (8.72, 10.66, 14.34, 16.28):
        slab("iron", (x, 1.50, 18.52), (.17, 2.57, .22))
        slab("white", (x, .56, 18.52), (.215, .63, .26))
    for x in (9.68, 15.32):
        slab("iron", (x, 1.51, 18.755), (1.69, 2.32, .12))
        for step in range(3):
            slab("metal", (x, 1.48+step*.38, 18.69), (1.53, .18, .065))
        spar("iron", (x, 2.85, 20), (x, 3.4, 20), .14, 6)

    # Winged postmark and stencilled depot number, high enough to survive
    # the rail. Only the existing finishes are used. No interaction beacon.
    slab("iron", (12.5, 1.50, 18.64), (3.19, 2.48, .37))
    slab("metal", (12.5, 1.865, 18.427), (3.02, 1.61, .07))
    slab("panel", (12.5, 1.865, 18.38), (2.84, 1.45, .058))
    for x in (11.59, 13.41):
        slab("white", (x, 1.865, 18.32), (.24, 1.11, .088))
        slab("white", (x-.21, 2.295, 18.32), (.18, .25, .088))
    for x in (12.22, 12.78):
        slab("white", (x, 1.865, 18.32), (.2, 1.11, .088))
    for y in (1.41, 2.32):
        slab("white", (12.5, y, 18.32), (.36, .2, .088))

    # Strapped crates step down to the launch end, the pennant marks the mail.
    for x, y, z, mat in ((5.58, .77, 19.75, "panel"), (7.18, .77, 19.75, "metal"),
                         (7.18, 1.85, 19.75, "panel"), (6.31, .77, 18.58, "iron")):
        slab(mat, (x, y, z), (1.55, 1.08, 1.13))
        for dx in (-.48, .48):
            slab("white", (x+dx, y, z), (.112, 1.089, 1.16))
    spar("iron", (5.08, .21, 18.14), (5.08, 3.55, 18.14), .064, 6)
    wing(5.10, 2.63, 6.49, 2.40, 18.11, 18.17, .76, "metal")
    for dx in (0, 1):
        spar("white", (5.14+dx*1.29, 3.31-dx*.22, 18.10), (5.79, 2.70, 18.10), .048, 5)

    # Three harbour floats. Stay beneath the station text even in a side view.
    for x, z in ((6.1, 15.9), (9.8, 15.1), (13.5, 14.3)):
        spar("metal", (x, -1.28, z), (x, -.8, z), .31, 7, .44)
        spar("white", (x, -.8, z), (x, -.62, z), .44, 7, .36)
        spar("metal", (x, -.62, z), (x, -.37, z), .36, 7, .13)
    h.basis()
