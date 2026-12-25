"""The Neon Arena's ten-metre pinball table, written by polish_neon.py.

Cabinet uses hall coordinates; Playfield and Crown use the frames that
game/scale/maps/neon/pinball.gd gives them. The ball path, the flipper pivots
and the three cap strokes stay in that script, so sizes here follow it.
"""
from math import cos, pi, sin, sqrt, tan, tau

import bpy
import numpy as np

from finish_kit import FRONT, X, Y, Z, Kit, dye, grow, looking, rounded, shade, star_outline, unit

V = lambda *p: np.array(p, float)
INK, BLACK, PLUM, NAVY = map(dye, ("10112a30", "090a1430", "37153830", "232b5030"))
PETROL, TEAL = map(dye, ("11466330", "117a8930"))
MERLOT, VELVET, RED, CREAM = map(dye, ("60143330", "a0174730", "ea284530", "fff0d030"))
BRONZE, GOLD, GILT = map(dye, ("b1652999", "efa54299", "ffdc8199"))
STEEL, CHROME = map(dye, ("a2bad499", "e6ecffcf"))
PEACH, BULB, CYAN, PINK, MINT = map(dye, ("ffac52ff", "fff2b4ff", "4ceaffff", "ff438bff", "53ffd0ff"))
HOT, WARM = dye("fff6cff2"), dye("ffb352f2")
SIDES = (-1, 1)

TABLE = [(14.94, -1.83), (15.68, -2.94), (17.30, -3.45), (21.95, -3.62), (23.84, -3.20), (24.94, -2.10),
         (24.94, 1.10), (23.84, 2.20), (21.95, 2.62), (17.30, 2.45), (15.68, 1.94), (14.94, .83)]
SLOPE = tan(.182)
POPPERS = [(-1.30, -1.69), (1.30, -1.69), (0, -.44)]


def bed(x):
    return 1.60+(x-19.94)*SLOPE


def letters(text, size, bold=.012, shear=.18):
    """Outlines of a line of type as faces in the XY plane, centred on its origin."""
    data = bpy.data.curves.new("Side art", "FONT")
    data.body, data.size, data.shear, data.offset = text, size, shear, bold
    data.space_character, data.resolution_u = 1.12, 3
    data.align_x, data.align_y = "CENTER", "CENTER"
    obj = bpy.data.objects.new("Side art", data)
    bpy.context.collection.objects.link(obj)
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    result = [tuple(v.co) for v in mesh.vertices], [tuple(p.vertices) for p in mesh.polygons]
    bpy.data.objects.remove(obj)
    return result


def cabinet():
    k = Kit()
    count = len(TABLE)
    middle = V(19.94, 0, -.5)
    def outward(a, b):
        n = np.cross(Y, V(b[0]-a[0], 0, b[1]-a[1]))
        n = unit(n)
        return n if n @ (V(a[0], 0, a[1])-middle) > 0 else -n
    normals = [outward(TABLE[i], TABLE[(i+1) % count]) for i in range(count)]
    mitres = []
    for i in range(count):
        p, q = normals[i-1], normals[i]
        mitres.append((p+q)/(1+p @ q))

    def moulding(profile, paints, height, angle=40):
        rows = [[V(x, height(x)+up, z)+m*out for (x, z), m in zip(TABLE, mitres)] for out, up in profile]
        k.loft(rows, paints, caps=False, angle=angle)

    # Lacquered bed, lighter toward the middle.
    points = [middle+Y*1.60]+[V(x, bed(x), z) for x, z in TABLE]
    k.part(points, [(0, (i+1) % count+1, i+1) for i in range(count)],
           np.array([shade(NAVY, 1.22)]+[shade(NAVY, .72)]*count), sheet=True)
    inner = [[V(x, bed(x)+.003, z)+m*o for (x, z), m in zip(TABLE, mitres)] for o in (-.22, -.185)]
    k.loft(inner, GOLD, caps=False, toward=Y)
    k.loft([[p-m*.055 for p, m in zip(row, mitres)] for row in inner], shade(TEAL, .9), caps=False, toward=Y)
    # Lock-down rail, neon groove and moulded base.
    moulding([(-.105, 0), (-.105, .070), (-.080, .100), (.025, .100), (.060, .080), (.072, .045), (.072, -.02), (.050, -.05),
              (.022, -.055), (.022, -.155), (.055, -.165), (.062, -.195), (.045, -.225), (.010, -.235), (.0, -.235)],
             [BRONZE, GOLD, GILT, GILT, GILT, GOLD, GOLD, BRONZE, INK, BRONZE, GOLD, GOLD, BRONZE, BRONZE], bed, 50)
    moulding([(.0, .345), (.030, .335), (.040, .30), (.055, .285), (.060, .19), (.085, .17), (.085, .075), (.055, .055), (.055, .02), (.075, .0), (.075, -.11)],
             [GOLD, GILT, BRONZE, GOLD, GOLD, GILT, GOLD, BLACK, BRONZE, BRONZE], lambda x: 0)
    moulding([(.0, .33), (.0, -.12)], shade(INK, 1), lambda x: 0)
    for s, tint in ((-1, PINK), (1, CYAN)):
        run = sorted([i for i in range(count) if (TABLE[i][1]+.5)*s > 0], key=lambda i: np.arctan2((TABLE[i][1]+.5)*s, TABLE[i][0]-19.94))
        path = [V(TABLE[i][0], bed(TABLE[i][0])-.105, TABLE[i][1])+mitres[i]*.045 for i in run]
        ends = []
        for x, i in ((TABLE[5][0], run[0]), (TABLE[0][0], run[-1])):
            ends.append(V(x, bed(x)-.105, -.5+s*.02)+(X if x > 20 else -X)*.045)
        k.tube([ends[0], *path, ends[1]], .021, tint, 7)

    for i in range(count):
        a, b = TABLE[i], TABLE[(i+1) % count]
        n = normals[i]
        u = np.cross(Y, n)
        start = V(a[0], 0, a[1])
        finish = V(b[0], 0, b[1])
        if u @ (finish-start) < 0:
            start, finish = finish, start
        length = np.linalg.norm(finish-start)
        def top(s):
            return bed(start[0]+(finish[0]-start[0])*s/length)
        # Side board.
        k.part([start+Y*.30, finish+Y*.30, finish+Y*(top(length)-.2), start+Y*(top(0)-.2)], [(0, 1, 2, 3)],
               np.array([shade(INK, 1.0)]*2+[shade(NAVY, .9)]*2), sheet=True)
        low = min(top(0), top(length))
        if low < .90:
            # The shallow toe takes a row of lamps instead of a painting.
            m = max(3, round(length/.34))
            for j in range(m):
                s = (j+.5)*length/m
                y = (.345+top(s)-.235)/2
                p = start+u*s+Y*y
                axes = np.column_stack([u, n, -Y])
                k.socketed(p, .052, HOT, WARM, [GILT, BRONZE], axes)
            continue
        inset = .135
        board = [(inset, .43), (length-inset, .43), (length-inset, top(length-inset)-.325), (inset, top(inset)-.325)]
        k.rim(start, board, [(-.058, .004), (-.045, .030), (-.012, .034), (0, 0)], [GOLD, GILT, BRONZE], u, Y)
        field = grow(board, -.058)
        k.part([start+u*x+Y*y+n*.005 for x, y in field], [(0, 1, 2, 3)],
               np.array([MERLOT, MERLOT, PLUM, PLUM]) if length < 4 else
               np.array([shade(PETROL, .75)]*2+[shade(NAVY, 1.05)]*2), sheet=True)
        if length < 4:
            medallion(k, start+u*length/2+Y*(.43+top(length/2)-.325)/2+n*.006, u, n,
                      min(length/2-.24, (low-.325-.43)/2+.02))
        else:
            side_art(k, start, u, n, length, top)
    # Turned corner columns cover every mitre.
    for (x, z), m in zip(TABLE, mitres):
        d = unit(m)
        h = bed(x)-.24-.32
        c = V(x, .32, z)-d*.012
        k.lathe(c, [(.078, 0), (.078, .03), (.056, .05), (.052, h*.5), (.056, h-.05), (.078, h-.03), (.078, h)],
                [GILT, GOLD, BRONZE, BRONZE, GOLD, GILT], 12, angle=50)
    # Slim lamp standards carry a tubular guard round the upper three sides.
    guard = [2, 3, 4, 5, 6, 7, 8, 9]
    def on_rail(i, f, up):
        a, b = TABLE[i], TABLE[(i+1) % count]
        x, z = a[0]+(b[0]-a[0])*f, a[1]+(b[1]-a[1])*f
        n = mitres[i]*(1-f)+mitres[(i+1) % count]*f
        return V(x, bed(x)+up, z)-n*.02
    path = [on_rail(1, 0, .40)]+[on_rail(i, 0, .40) for i in guard]+[on_rail(9, 1, .40)]
    k.tube(path, .021, GOLD, 8)
    spots = []
    for i in (1, *guard):
        m = max(1, round(np.hypot(TABLE[(i+1) % count][0]-TABLE[i][0], TABLE[(i+1) % count][1]-TABLE[i][1])/1.12))
        spots += [on_rail(i, j/m, .10) for j in range(m)]
    for p in spots+[on_rail(9, 1, .10)]:
        k.lathe(p, [(.058, 0), (.056, .014), (.022, .055), (.018, .26), (.032, .285), (.032, .325), (.020, .350), (.044, .385), (.044, .402)],
                [GILT, GOLD, BRONZE, GOLD, GILT, GOLD, GOLD, GILT], 8, angle=50)
        k.globe(p+Y*.448, .062, HOT, WARM)
    return k


def medallion(k, c, u, n, r):
    """Sunburst boss for the short sides."""
    v = Y
    for i in range(24):
        a = tau*i/24
        w = .062
        q = r*(1.0 if i % 2 else .84)
        k.flat(c, [(.52*r*cos(a-w), .52*r*sin(a-w)), (q*cos(a-w*.8), q*sin(a-w*.8)), (q*cos(a+w*.8), q*sin(a+w*.8)), (.52*r*cos(a+w), .52*r*sin(a+w))],
               GOLD if i % 2 else BRONZE, u, v)
    axes = np.column_stack([u, n, -v])
    k.lathe(c, [(r*.60, 0), (r*.60, .014), (r*.545, .020), (r*.53, .008), (0, .008)], [GILT, GILT, GOLD, NAVY], 28, axes)
    k.star(c+n*.012, r*.46, r*.13, GILT, shade(GOLD, .82), u, v, back=.004)


def side_art(k, start, u, n, length, top):
    """A silver ball runs up the long side ahead of its own light trails."""
    rising = 1 if top(length) > top(0) else -1
    def at(t, up, out=0):
        """t runs from the toe to the head, up is measured from the sloping centre line."""
        s = length*t if rising > 0 else length*(1-t)
        centre = (.43+top(s)-.325)/2
        return start+u*s+Y*(centre+up)+n*(.006+out)
    ball_t, r = .800, .27
    b = at(ball_t, 0)
    # Rays behind the ball, trimmed by the frame.
    for i in range(30):
        a = tau*i/30
        reach = .52 if i % 2 else .44
        d, w = V(cos(a), sin(a)), .040
        reach = min(reach, .50/max(abs(d[1]), .01))
        k.flat(b, [tuple(.33*V(cos(a-w), sin(a-w))), tuple(reach*V(cos(a-w*.8), sin(a-w*.8))), tuple(reach*V(cos(a+w*.8), sin(a+w*.8))), tuple(.33*V(cos(a+w), sin(a+w)))],
               GOLD if i % 2 else BRONZE, u, Y)
    for j, (paint, off, wide) in enumerate(((PINK, .200, .030), (GOLD, .150, .022), (CYAN, -.150, .022), (PINK, -.200, .030))):
        path = []
        for i in range(25):
            t = .045+(ball_t-.045-.015)*i/24
            f = i/24
            path.append((t, off*(.62+.38*f)+.012*sin(f*7+j), wide*(.35+.65*f)))
        rows = [[at(t, o+s*w/2, .010) for t, o, w in path] for s in (-1, 1)]
        k.loft(rows, paint, closed=False, caps=False, toward=n)
    axes = np.column_stack([u, n, -Y])
    k.lathe(b, [(r*1.16, 0), (r*1.16, .012), (r*1.06, .020), (r*1.04, .010)], [GILT, GILT, GOLD], 36, axes)
    k.ball(b+n*.004, (r, r*.52, r), CHROME, 28, 8, axes, low=0)
    # Raised title. It leans with the slope of the table.
    points, faces = letters("STAR PINBALL", .335)
    lift = SLOPE
    width = max(p[0] for p in points)-min(p[0] for p in points)
    size = min(1.0, 2.75/width)
    centre = at(.385, 0)
    def place(p, out):
        x, y = p[0]*size, p[1]*size
        return centre+u*x+Y*(y+x*lift*.62*rising)+n*out
    k.part([place(p, .009) for p in [(x+.016, y-.014, 0) for x, y, _ in points]], faces, MERLOT, sheet=True)
    k.part([place(p, .018) for p in points], faces, CREAM, sheet=True)
    for t, off, q in ((.095, .03, .05), (.655, .285, .06), (.690, -.285, .045), (.935, .27, .075), (.945, -.25, .055), (.66, .02, .055)):
        k.star(at(t, off, .004), q, .022, GILT, shade(GOLD, .8), u, Y, back=.003)


def playfield():
    k = Kit()
    for x, z in POPPERS:
        c = V(x, 0, z)
        k.ring(c+Y*.012, .652, .010, GOLD, 28, 4)
        k.lathe(c, [(.585, 0), (.590, .035), (.565, .070), (.500, .088), (.455, .088)], [BRONZE, GILT, GOLD, BRONZE], 28)
        for i in range(14):
            a = tau*(i+.5)/14
            k.ball(c+V(.530*cos(a), .080, .530*sin(a)), (.022, .018, .022), HOT, 5, 2, low=-.1)
        k.lathe(c, [(.425, .085), (.425, .385), (.41, .400), (0, .400)], [BULB, GOLD, BRONZE], 28)
        for i in range(14):
            a = tau*i/14
            d = V(cos(a), 0, sin(a))
            k.bar(c+d*.430+Y*.088, c+d*.430+Y*.390, .026, GOLD, .022, 0)
        for y in (.115, .245):
            k.ring(c+Y*y, .440, .013, BRONZE, 14, 3)
    for s in SIDES:
        sling(k, s)
        pivot = V(s*1.72, 0, 3.03)
        k.lathe(pivot, [(.285, 0), (.285, .022), (.262, .044), (.225, .046), (.215, .060), (0, .060)], [GILT, GILT, GOLD, BLACK, STEEL], 24)
        # Stand-up post on each bank.
        c = V(s*2.749, 0, .675)
        k.lathe(c, [(.190, 0), (.194, .02), (.150, .05), (.140, .10)], [GOLD, GILT, BRONZE], 20)
        k.lathe(c+Y*.10, [(.150, 0), (.188, .02), (.194, .06), (.194, .13), (.188, .17), (.150, .19)], RED, 24, angle=60)
        k.lathe(c+Y*.29, [(.140, 0), (.140, .035), (.186, .050), (.190, .085), (.170, .105), (0, .112)], [BRONZE, GOLD, GILT, GILT, VELVET], 24)
        k.star(c+Y*.398, .135, .030, GILT, shade(GOLD, .82), X, -Z)
        ramp(k, s)
        for i in range(5):
            p = V(s*2.942, 0, -2.132+i*.498)
            k.box(p+Y*.12, (.13, .24, .43), BRONZE, .018)
            k.box(p+Y*.246, (.10, .020, .39), GILT, .008)
            k.box(p+V(-s*.066, .125, 0), (.018, .165, .350), GOLD, .006)
            k.box(p+V(-s*.076, .125, 0), (.014, .120, .300), PEACH if i % 2 else PINK, .005)
    jewels(k)
    drain(k)
    plunger(k)
    return k


def capsule(a, b, r, n=7):
    a, b = np.asarray(a, float), np.asarray(b, float)
    base = np.arctan2(*(b-a)[::-1])
    return ([tuple(a+r*V(cos(t), sin(t))) for t in np.linspace(base+pi/2, base+pi*1.5, n)] +
            [tuple(b+r*V(cos(t), sin(t))) for t in np.linspace(base-pi/2, base+pi/2, n)])


def sling(k, s):
    a, b = (s*2.416, 1.26), (s*2.006, 2.553)
    def plan(p, q, r):      # The plan is mirrored so that u x v points up.
        return capsule((p[0], -p[1]), (q[0], -q[1]), r)
    for p in (a, b):
        c = V(p[0], 0, p[1])
        k.lathe(c, [(.135, 0), (.135, .02), (.080, .045), (.070, .10), (.070, .36)], [GILT, GOLD, STEEL, CHROME], 16)
    # Two red rubbers under a lit plastic with a gilt edge.
    for y in (.13, .235):
        k.rim((0, y, 0), plan(a, b, .066), [(0, .032), (.028, .030), (.040, .010), (.040, -.010), (.028, -.030), (0, -.032)], RED, X, -Z, 60)
    k.slab((0, .335, 0), plan(a, b, .092), .030, PEACH, .004, X, -Z)
    k.slab((0, .372, 0), plan(a, b, .122), .044, GOLD, .014, X, -Z, face=GILT)
    k.slab((0, .396, 0), plan(a, b, .096), .010, VELVET, .003, X, -Z)
    for p in (a, b):
        k.lathe((p[0], .400, p[1]), [(.044, 0), (.044, .014), (.030, .026), (0, .028)], CHROME, 6, angle=20)
    d = unit(V(b[0]-a[0], 0, b[1]-a[1]))
    side = np.cross(d, Y)
    m = V((a[0]+b[0])/2, .4015, (a[1]+b[1])/2)
    for i in range(5):
        c = m+d*((i-2)*.18)
        k.flat(c, [(-.052, -.042), (0, .010), (.052, -.042), (.052, -.008), (0, .046), (-.052, -.008)], GILT, side, -d)


def ramp(k, s):
    """Four-wire return with cradles, on slender stanchions."""
    steps = 24
    def course(t):
        a = t*tau*1.18+.42
        x = 2.44+(.32+.166*sin(t*pi))*sin(a)-.59*t**3
        return V(s*x, .307+1.36*t+.218*sin(t*pi), 3.12-6.58*t+.461*cos(a))
    def frame(t):
        tangent = unit(course(min(t+.004, 1))-course(max(t-.004, 0)))
        side = unit(np.cross(Y, tangent))
        return course(t)+V(-s*.09, .06, 0), side, np.cross(tangent, side), tangent
    lines = {(-.066, -.072): (.017, CHROME), (.066, -.072): (.017, CHROME), (-.112, .040): (.0145, STEEL), (.112, .040): (.0145, STEEL)}
    frames = [frame(i/steps) for i in range(steps+1)]
    for (x, y), (r, paint) in lines.items():
        k.tube([c+side*x+up*y for c, side, up, _ in frames], r, paint, 4)
    k.tube([c-up*.128 for c, side, up, _ in frames], .024, PINK if s < 0 else CYAN, 5)
    for i in range(13):
        c, side, up, tangent = frame(i/12)
        cradle = [c+side*.124*sin(q)-up*(.124*cos(q)-.020) for q in np.linspace(-1.75, 1.75, 7)]
        k.tube(cradle, .011, GOLD if i % 2 else STEEL, 3)
    for t in (0, 1):
        c, side, up, tangent = frame(t)
        k.ring(c+up*.02, .150, .022, GILT, 16, 4, np.column_stack([side, tangent, -up]))
    for i in range(8):
        t = i/7
        c, side, up, _ = frame(t)
        p = course(t)
        foot = V(p[0], 0, p[2])
        low = c-up*.104
        neck = V(p[0], max(low[1]-.10, .10), p[2])
        k.lathe(foot, [(.085, 0), (.085, .018), (.050, .034), (.026, .055)], [GILT, GOLD, BRONZE], 8)
        k.tube([foot+Y*.03, neck, (neck+low)/2+V(0, .02, 0), low], .0195, GOLD, 5)
        k.ball(neck, .036, GILT, 6, 4)


def jewels(k):
    """Three upright targets: star, ring and cut stone."""
    for i in range(3):
        foot = V((i-1)*1.642, 0, -3.59+.204*abs(i-1))
        glow = (PEACH, MINT, PINK)[i]
        k.lathe(foot, [(.470, 0), (.470, .050), (.440, .085), (.300, .110), (.180, .135), (.070, .20), (.052, .30)],
                [BRONZE, GILT, GOLD, GOLD, GILT, GOLD], 24, angle=45)
        k.ring(foot+Y*.090, .375, .024, glow, 24, 4)
        c = foot+Y*.86
        if i == 0:
            k.slab(c-Z*.030, star_outline(.660, .50), .09, GOLD, .016, face=BRONZE)
            k.slab(c+Z*.020, star_outline(.560, .50), .03, BULB, .004)
            k.star(c+Z*.034, .470, .150, VELVET, MERLOT, ratio=.48)
            k.ball(c+Z*.175, .055, GILT, 10, 6)
            k.star(c-Z*.072, .50, .07, GILT, BRONZE, -X, Y, ratio=.48)
        elif i == 1:
            k.lathe(c-Z*.07, [(.0, 0), (.500, 0), (.535, .030), (.535, .110), (.500, .140), (.430, .120), (.415, .070), (.300, .060), (.285, .095), (.235, .100), (.225, .060), (0, .060)],
                    [BRONZE, GOLD, GOLD, GILT, GOLD, PETROL, TEAL, GILT, GOLD, PETROL, NAVY], 36, FRONT, angle=50)
            k.ring(c+Z*.035, .368, .026, MINT, 30, 5, FRONT)
            k.ball(c-Z*.005, (.150, .150, .120), CHROME, 20, 5, FRONT, low=0)
            back = np.column_stack([-X, -Z, -Y])
            k.ring(c-Z*.070, .40, .022, GILT, 24, 4, back)
            k.star(c-Z*.070, .30, .05, GILT, BRONZE, -X, Y)
            for j in range(12):
                a = tau*j/12
                k.lathe(c+V(.468*cos(a), .468*sin(a), .060), [(.018, 0), (.018, .012), (0, .018)], CREAM, 6, FRONT)
        else:
            # Step-cut stone in a gilt claw.
            ring = lambda r, z, off=0.0: [c+V(r*cos(pi/2+pi*j/4+off), r*sin(pi/2+pi*j/4+off)*(1.0), z) for j in range(8)]
            k.loft([ring(.600, -.09), ring(.600, .02), ring(.545, .035), ring(.525, .0)], [GOLD, GILT, BRONZE], caps=False, angle=20)
            k.flat(c-Z*.09, [(-p[0]+c[0], p[1]-c[1]) for p in ring(.600, 0)], BRONZE, -X, Y)
            k.star(c-Z*.088, .44, .06, GILT, GOLD, -X, Y, points=4, ratio=.40)
            stone = [ring(.525, .0), ring(.400, .115, pi/8), ring(.235, .175)]
            tones = [shade(PINK, q)*V(1, 1, 1, 0)+V(0, 0, 0, 0xcf/255) for q in (.95, .60, .78, .45, .70, .52, .88, .40)]
            points = [p for r in stone for p in r]
            faces, paints = [], []
            for band in range(2):
                for j in range(8):
                    a, b, e, f = band*8+j, band*8+(j+1) % 8, (band+1)*8+j, (band+1)*8+(j+1) % 8
                    pair = ((a, b, e), (b, f, e)) if band == 0 else ((a, b, f), (a, f, e))
                    for q, tri in enumerate(pair):
                        faces.append(tri)
                        paints.append(tones[(j*2+q*3+band) % 8])
            faces.append(tuple(range(16, 24)))
            paints.append(tones[0])
            k.part(points, faces, paints, 4, sheet=True)
            for j in range(4):
                a = pi/2+pi*j/2
                k.ball(c+V(.548*cos(a), .548*sin(a), .035), (.040, .040, .028), GILT, 10, 6)


def drain(k):
    c = V(0, 0, 4.301)
    k.lathe(c, [(.512, 0), (.512, .030), (.485, .060), (.445, .060), (.430, .030), (.430, .012), (0, .012)],
            [GOLD, GILT, GILT, GOLD, BRONZE, BLACK], 36)
    for i in range(-3, 4):
        x = i*.112
        k.tube([c+V(x, .036, -sqrt(.43**2-x*x)), c+V(x, .036, sqrt(.43**2-x*x))], .017, BRONZE, 6)


def plunger(k):
    c = V(2.572, .245, 1.86)
    k.slab((2.572, .012, 1.86), rounded(.30, 1.16, .06, 3), .024, INK, .006, X, -Z, edge=GOLD)
    for s in SIDES:
        e = c+Z*s*.466
        k.slab(e-Y*.10, rounded(.27, .27, .03, 2), .125, BRONZE, .012)
        k.lathe(e-Z*.076, [(.060, 0), (.150, 0), (.172, .020), (.172, .132), (.150, .152), (.060, .152)], [GOLD, GILT, GOLD, GILT, GOLD], 22, FRONT)
    k.tube([c-Z*.62, c+Z*.60], .050, CHROME, 14)
    path = [c+V(.106*cos(a), .106*sin(a), -.378+.756*a/(tau*7)) for a in np.linspace(0, tau*7, 64)]
    k.tube(path, .019, STEEL, 4)
    k.lathe(c+Z*.545, [(.05, 0), (.075, .012), (.075, .040), (.05, .055)], GILT, 16, FRONT)
    k.ball(c+Z*.692, (.142, .142, .125), RED, 18, 9)


def flipper():
    k = Kit()
    def plan(grow_by):
        return capsule_taper(.218+grow_by, .131+grow_by)
    def capsule_taper(r0, r1, n=13):
        return ([(r0*cos(t), r0*sin(t)) for t in np.linspace(pi/2, pi*1.5, n)] +
                [(1.344+r1*cos(t), r1*sin(t)) for t in np.linspace(-pi/2, pi/2, n)])
    # u x v = X x -Z points up.
    k.slab((0, .092, 0), plan(-.012), .046, GOLD, .010, X, -Z)
    k.rim((0, 0, 0), plan(-.03), [(0, .377), (.022, .374), (.030, .352), (.030, .140), (.022, .118), (0, .115)], RED, X, -Z, 60)
    for y in (.205, .285):
        k.rim((0, 0, 0), plan(-.004), [(0, y+.012), (.004, y), (0, y-.012)], shade(RED, .62), X, -Z, 80)
    k.slab((0, .398, 0), plan(-.002), .044, GOLD, .012, X, -Z, face=GILT)
    k.slab((0, .428, 0), plan(-.030), .034, CREAM, .010, X, -Z)
    chevron = lambda x, w: [(x, w), (x+.10, 0), (x, -w), (x+.045, -w), (x+.145, 0), (x+.045, w)]
    for i in range(3):
        k.flat((0, .4465, 0), chevron(.50+i*.20, .085-.012*i), (PINK, GOLD, BRONZE)[i], X, -Z)
    k.lathe((0, .440, 0), [(.150, 0), (.150, .016), (.120, .034), (.085, .036)], [GILT, GOLD, BRONZE], 22)
    k.lathe((0, .474, 0), [(.082, 0), (.082, .010), (.062, .024), (0, .026)], CHROME, 6, angle=20)
    k.lathe((1.344, .443, 0), [(.052, 0), (.052, .008), (0, .020)], GILT, 14)
    return k


def cap():
    """Hollow, so the lit drum disappears into it on the down stroke."""
    k = Kit()
    k.lathe((0, 0, 0), [(.450, .150), (.455, .0), (.495, .0), (.515, .018), (.519, .050), (.516, .110), (.490, .150), (.440, .170)],
            [INK, GOLD, GILT, RED, RED, RED, GILT], 32, angle=62)
    k.lathe((0, 0, 0), [(.440, .170), (.425, .182), (.340, .204), (.18, .216), (0, .220)], [GOLD, VELVET, VELVET, VELVET], 32, angle=60)
    k.ring((0, .180, 0), .405, .014, PINK, 32, 6)
    k.star((0, .205, 0), .300, .058, GILT, shade(GOLD, .84), X, -Z)
    return k


def crown():
    """Sign bridge over the head of the table."""
    k = Kit()
    rx, ry, spring = 2.79, 1.53, 1.77
    def path(o, z, n=32):
        return [V((rx+o)*cos(pi*i/n), spring+(ry+o)*sin(pi*i/n), z) for i in range(n+1)]
    section = [(-.115, -.06), (-.115, .06), (-.100, .088), (-.075, .088), (-.062, .062), (-.062, .040), (.062, .040), (.062, .062), (.075, .088), (.100, .088),
               (.115, .06), (.115, -.06), (.09, -.088), (-.09, -.088)]
    paints = [BRONZE, GILT, GOLD, GILT, BRONZE, MERLOT, BRONZE, GILT, GOLD, GILT, BRONZE, GOLD, BRONZE]
    k.loft([path(o, z) for o, z in (section+section[:1])[::-1]], (paints+[GOLD])[::-1], closed=False, caps=False, angle=40, sheet=True)
    for a in np.linspace(.12, pi-.12, 19):
        if abs(a-pi/2) < .16:
            continue
        p = V(rx*cos(a), spring+ry*sin(a), .040)
        k.socketed(p, .055, HOT, WARM, [GILT, BRONZE], FRONT)
    for o, z, tint in ((-.19, .02, PINK), (-.27, -.02, CYAN)):
        k.tube(path(o, z), .024, tint, 6)
    for s in SIDES:
        end = V(s*rx, spring, 0)
        k.lathe(end-Y*.16, [(0, 0), (.055, .02), (.075, .07), (.060, .115), (.125, .135), (.125, .165)], [GILT, GOLD, GOLD, GILT, GILT], 18, angle=50)
        # Splayed legs, with a sweep of brass carrying the overhanging ends.
        foot, head = V(s*1.43, .02, -.032), V(s*2.19, 2.72, -.032)
        k.lathe(foot-Y*.02, [(.20, 0), (.20, .05), (.13, .08), (.10, .16)], [GILT, GOLD, BRONZE], 18, angle=50)
        k.tube([foot+Y*.04, head], [.082, .058], GOLD, 12)
        d = unit(head-foot)
        for t in (.30, .62, 1.55, 2.3):
            k.lathe(foot+d*t, [(.070, 0), (.092, .012), (.092, .048), (.070, .060)], GILT, 14, looking(d))
        k.tube([foot+V(s*.012, .07, .082), head+V(-s*.02, -.05, .066)], .018, CYAN, 6)
        a, b, c = foot+d*.62, V(s*2.42, .92, -.032), end-Y*.05-Z*.032
        k.tube([a*(1-t)**2+b*2*t*(1-t)+c*t*t for t in np.linspace(0, 1, 13)], .040, BRONZE, 9)
        k.tube([V(s*1.40, 2.38, .02), V(s*2.09, 2.38, -.02)], .034, GOLD, 9)
        # Three stepped wings flank the title.
        for i in range(3):
            k.slab((s*(1.60), 2.38+(i-1)*.105, .078), [(-.13, -.034), (.30-.075*abs(i-1), -.034), (.36-.075*abs(i-1), .034), (-.13, .034)] if s > 0 else
                   [(.13, -.034), (-.30+.075*abs(i-1), -.034), (-.36+.075*abs(i-1), .034), (.13, .034)], .05, (GOLD, GILT, GOLD)[i], .012)
    k.slab((0, 2.38, .066), rounded(2.98, .50, .20, 6), .110, GOLD, .020, edge=BRONZE, face=GILT)
    k.slab((0, 2.38, .124), rounded(2.86, .39, .155, 6), .014, PLUM, .003, face=dye("240d2830"))
    k.rim((0, 2.38, .130), rounded(2.70, .335, .13, 6), [(-.012, 0), (0, .012), (.012, 0)], CYAN)
    k.slab((0, 2.38, .008), rounded(2.80, .36, .14, 6), .012, BRONZE, .004, -X, Y, face=PLUM)
    k.rim((0, 2.38, .002), rounded(2.66, .27, .11, 6), [(-.010, 0), (0, .010), (.010, 0)], GILT, -X, Y)
    for i in range(-2, 3):
        k.star((i*.46, 2.38, .001), .105-.012*abs(i), .035, GILT, GOLD, -X, Y)
    # Folded star over a fan of brass blades.
    c = V(0, 3.36, .06)
    for i in range(11):
        a = pi/2+(i-5)*.25
        d = V(cos(a), sin(a), 0)
        reach = .84-.035*abs(i-5) if i % 2 else .72-.035*abs(i-5)
        k.bar(c+d*.20, c+d*reach, .072, GILT if i % 2 else BRONZE, .045, .010)
    k.slab(c+Z*.030, star_outline(.640, .50), .075, GOLD, .014)
    k.slab(c+Z*.072, star_outline(.565, .50), .018, PINK, .003)
    k.star(c+Z*.080, .480, .150, GILT, shade(GOLD, .82), ratio=.48)
    # The back is a plain brass skin with the same star.
    k.star(c-Z*.010, .56, .10, GOLD, BRONZE, -X, Y, back=.0)
    return k


def table_parts():
    return {"Cabinet": cabinet(), "Playfield": playfield(), "Crown": crown(), "Flipper": flipper(), "Cap": cap()}
