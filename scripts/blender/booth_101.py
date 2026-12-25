"""Stage-left sound booth in the first 3.54 m acoustic bay. Metres, +Z into club."""

from math import cos, pi, sin

from prop_mesh import material, point


CENTER = -10.57
HALF = 14 * 3.54 / 36  # land both jambs between acoustic ribs
SILL, HEAD = 1.34, 3.68


def cut_panel(wall, left, right, low, high, back, front, finish):
    lo, hi = CENTER - HALF, CENTER + HALF
    assert left < lo < hi < right
    for x0, x1, y0, y1 in ((left, lo, low, high), (hi, right, low, high),
                           (lo, hi, low, SILL), (lo, hi, HEAD, high)):
        wall.block("Booth support", x0, x1, y0, y1, back, front, finish)


def rib_spans(x):
    return [(1.110, SILL), (HEAD, 4.658)] if abs(x - CENTER) < HALF else [(1.110, 4.658)]


def build_booth(wall, finishes):
    copper, black, blue = (finishes[k] for k in ("dark_metal", "shadow", "lens"))
    coral = material("Backlit vermilion velvet", "ca425a", 0, 0.56, 0.36)
    cream = material("Ivory dial light", "ffcf83", 0, 0.38, 0.78)

    def block(name, x, y, width, height, back, front, finish, bevel=0):
        wall.block(name, CENTER+x-width/2, CENTER+x+width/2, y-height/2, y+height/2,
                   back, front, finish, bevel)

    # Deep sealed shadow box. No alpha plane or second wall behind its contents.
    block("Velvet lining", 0, 2.51, 2*HALF, HEAD-SILL, -1.64, -1.60, coral)
    wall.frame("Booth returns", CENTER-HALF, CENTER+HALF, SILL, HEAD, -1.60, 0.085, 0.068, black)
    wall.frame("Bronze surround", CENTER-HALF-.058, CENTER+HALF+.058, SILL-.058,
               HEAD+.058, 0.074, 0.137, .132, copper)
    block("Task strip", 0, 3.618, 2.25, .029, .136, .142, cream)
    for i in range(-5, 6):
        block("Curtain fold", i*.242, 2.50, .085, 2.18, -1.601, -1.52, finishes["oxblood"], .015)

    # Instrument faces are opaque patches bonded to the woodwork. The console
    # slopes back so the record is visible even below turntable height.
    def face(finish, coords):
        vertices, uv, polys = wall.batch[finish]
        polys.append(tuple(range(len(vertices), len(vertices)+len(coords))))
        for x, y, depth in coords:
            p = (CENTER+x, y, depth)
            vertices.append(point((p[0], y, wall.origin[1]+depth)))
            uv.append(p)

    def arc(finish, x, y, depth, radius, width, n, half=False, deck=False, rear=None):
        def at(i, r):
            a = i*pi*(1 if half else 2)/n
            h = r*sin(a)
            return (x+r*cos(a), y+h*(.63 if deck else 1), depth-h*(.77 if deck else 0))
        for i in range(n):
            points = [at(i, radius), at(i+1, radius)]
            if width < radius:
                points.extend((at(i+1, radius-width), at(i, radius-width)))
            else:
                points.append((x, y, depth))
            face(finish, points)
            if rear is not None:
                for a, b in ((points[0], points[1]), (points[2], points[3])):
                    face(finish, [b, a, (*a[:2], rear), (*b[:2], rear)])

    # Align the dial with the headphones to keep the digits apart at approach.
    for x in (-1.10, -.36):
        block("Badge standoff", x, 2.94, .067, .12, -1.605, -.455, copper)
    block("Call sign", -.62, 2.90, 1.31, .815, -.46, -.33, black, .042)
    for x in (-1.005, -.235):
        block("One", x, 2.90, .109, .527, -.331, -.316, cream)
        block("Serif", x-.085, 3.104, .065, .119, -.331, -.316, cream)
    wall.frame("Zero", CENTER-.766, CENTER-.474, 2.636, 3.164, -.331, -.316, .084, cream)

    # Hanging cans at a separate depth from both the dial and the sloped deck.
    block("Headphone hook", .467, 3.265, .127, .086, -1.54, -.21, copper)
    block("Hook stop", .467, 3.29, .16, .125, -.22, -.16, black, .023)
    arc(black, .467, 2.903, -.29, .497, .095, 14, half=True, rear=-.38)
    arc(cream, .467, 2.903, -.286, .478, .036, 14, half=True)
    for side in (-1, 1):
        x = .467+side*.44
        block("Yoke", x, 2.80, .098, .219, -.38, -.29, copper)
        block("Ear cup", x, 2.59, .21, .375, -.455, -.17, black, .065)
        block("Pad", x-side*.131, 2.59, .06, .30, -.415, -.20, finishes["metal"], .021)
        block("Inlay", x, 2.59, .09, .21, -.171, -.159, blue, .033)

    wall.prism("Mixer", CENTER-1.31, CENTER+1.31,
               [(1.403, -1.47), (2.197, -1.47), (2.197, -1.09),
                (1.441, -.166), (1.403, -.166)], black)
    for radius, depth, mat in ((.558, -.624, copper), (.515, -.617, black),
                               (.162, -.61, coral), (.045, -.604, cream)):
        arc(mat, -.617, 1.819, depth, radius, radius, 32 if radius > .2 else 16, deck=True)
    arc(blue, -.617, 1.819, -.612, .449, .014, 28, deck=True)
    for i in range(6):
        x = .13+.187*i
        h = (.185, .32, .49, .24, .42, .30)[i]
        face(blue if i < 4 else cream, [(x, 1.56, -.294), (x+.106, 1.56, -.294),
             (x+.106, 1.56+h, -.294-h*.77/.63), (x, 1.56+h, -.294-h*.77/.63)])
        block("Fader", x+.053, 1.505, .129, .064, -.30, -.198, finishes["metal"], .013)
