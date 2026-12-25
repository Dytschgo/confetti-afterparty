"""Close-range scenery for the Neon Arena, one variant per placed object.
Run: blender -b --factory-startup -P scripts/blender/polish_neon.py
Every variant wears the hall's painted finish, so a whole set joins one draw.
"""
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
import sys

import numpy as np

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from finish_kit import (FRONT, SIDE, UP, X, Y, Z, Kit, circle, dye, grow, looking, mix, rounded,
                        shade, star_outline, turn_x, turn_y, turn_z, unit, write)
from polish_neon_pinball import table_parts

OUT = HERE.parents[1] / "assets/props/rebuild"
V = lambda *p: np.array(p, float)

INK, BLACK, PLUM, NAVY = map(dye, ("10112a30", "090a1430", "37153830", "232b5030"))
SLATE, PETROL, TEAL = map(dye, ("48547730", "11466330", "117a8930"))
MERLOT, VELVET, RED, CREAM = map(dye, ("60143330", "a0174730", "ea284530", "fff0d030"))
OCHRE, BRONZE, GOLD, GILT = map(dye, ("f49f1f30", "b1652999", "efa54299", "ffdc8199"))
STEEL, CHROME, LACQUER = map(dye, ("a2bad499", "e6ecffcf", "202143cf"))
BULB, CYAN = map(dye, ("fff2b4ff", "4ceaffff"))
PINK = dye("ff438bff")
HOT, WARM = dye("fff6cff2"), dye("ffb352f2")    # Round lamps: finish.gdshader rounds these off.
SIDES = (-1, 1)


def cloth(paint, k=1.0):
    return np.append(np.clip(paint[:3]*k, 0, 1), 0x18/255)


def bolt(k, at, r, axes=FRONT, paint=GILT):
    k.lathe(at, [(r, 0), (r, r*.45), (r*.6, r*.8), (0, r*.8)], paint, 8, axes)


# ---------------------------------------------------------------- 11 dressing room
MIRROR = [(x, y+1.91) for x, y in rounded(1.98, 1.62, (.44, .44, .07, .07), 7)]


def dressing_table():
    k = Kit()
    # Panelled wall: dado, two fluted reeds and a gilt picture frame round the star.
    k.box((0, 2.54, .03), (3.36, 4.98, .06), MERLOT, 0)
    k.box((0, .075, .075), (3.36, .15, .05), BRONZE, .012)
    k.box((0, 4.18+.79, .08), (3.36, .055, .07), GOLD, .015)
    k.box((0, 3.10, .075), (3.36, .05, .06), GOLD, .015)
    for s in SIDES:
        k.rim((s*1.20, 4.02, .06), rounded(.66, 1.58, .06, 2), [(-.05, .012), (-.03, .03), (0, .03), (.012, 0)],
              [GOLD, GILT, BRONZE])
        k.flat((s*1.20, 4.02, .063), rounded(.56, 1.48, .05, 2), shade(MERLOT, .78))
        for i in range(3):
            x = s*(1.245+.115*i)
            k.lathe((x, 1.14, .062), [(.045, 0), (.045, 1.86)], [VELVET], 6, UP, 0, pi, squash=.8)
            k.ball((x, 3.0, .062), (.045, .045, .036), VELVET, 8, 3, low=0)
        k.box((s*1.36, 1.10, .075), (.40, .045, .07), GOLD, .012)
    k.rim((0, 4.02, .06), circle(.70, 40), [(-.05, .012), (-.03, .034), (0, .034), (.012, 0)], [GOLD, GILT, BRONZE])
    k.flat((0, 4.02, .063), circle(.65, 40), shade(PLUM, 1.0))
    for i in range(20):
        a = tau*(i+.5)/20
        u = V(cos(a), sin(a))
        w = V(-u[1], u[0])*.018
        k.flat((0, 4.02, .066), [tuple(u*.42-w*.4), tuple(u*.60-w), tuple(u*.60+w), tuple(u*.42+w*.4)], BRONZE)
    k.star((0, 4.02, .075), .47, .13, GILT, shade(GOLD, .86), back=.015)
    # Mirror frame: a gilt bead, an enamel channel for the lamps and a brass roll.
    k.rim((0, 0, .0), MIRROR, [(-.03, .078), (0, .078), (.004, .098), (.018, .103), (.030, .086)], [BRONZE, BRONZE, GILT, GOLD])
    k.rim((0, 0, .0), MIRROR, [(.030, .086), (.122, .086)], PETROL)
    k.rim((0, 0, .0), MIRROR, [(.122, .086), (.126, .122), (.142, .138), (.162, .136), (.176, .112), (.178, .05)],
          [GOLD, GILT, GILT, GOLD, BRONZE], angle=60)
    spots = [(s*1.066, 1.24+.262*i) for s in SIDES for i in range(5)]
    spots += [(.0, 2.796), (-.30, 2.796), (.30, 2.796)]
    spots += [(s*(.55+.516*sin(a)), 2.28+.516*cos(a)) for s in SIDES for a in (.10, .80)]
    for x, y in spots:
        k.socketed((x, y, .086), .054, HOT, WARM, [GILT, BRONZE], FRONT)
    # Bow-ended drawers on a dark plinth, with a kneehole for the stool.
    for s in SIDES:
        plan = [(s*x, y) for x, y in ((.47, 0), (.47, .318), (1.22, .318), (1.30, .298), (1.355, .245), (1.375, .16), (1.375, 0))]
        k.slab((0, .035, 0), [(x*.985, y*.93) for x, y in plan], .07, INK, 0, X, Z, angle=30)
        k.slab((0, .495, 0), plan, .85, PETROL, .006, X, Z, angle=50)
        k.slab((0, .082, 0), grow([p for p in (plan if s > 0 else plan[::-1])], .008), .022, GOLD, .006, X, Z)
        for i in range(3):
            y = .222+.262*i
            k.slab((s*.842, y, .327), rounded(.70, .238, .022, 2), .02, shade(PETROL, 1.28), .007)
            k.rim((s*.842, y, .334), rounded(.61, .148, .012, 1), [(-.008, .0035), (.0, .007), (.008, .0035)], [GOLD, GOLD])
            for q in SIDES:
                k.lathe((s*.842+q*.115, y, .335), [(.014, 0), (.009, .012), (.009, .03)], GOLD, 8, FRONT)
            k.tube([(s*.842-.145, y, .366), (s*.842+.145, y, .366)], .0105, GILT, 8)
    k.box((0, .495, .025), (.95, .87, .05), INK, 0)
    k.box((0, .868, .166), (.95, .125, .30), PETROL, .004)
    k.slab((0, .866, .322), rounded(.88, .10, .016, 2), .02, shade(PETROL, 1.28), .006)
    k.star((0, .866, .332), .042, .014, GILT, GOLD)
    for s in SIDES:
        k.tube([(s*.08, .866, .336), (s*.36, .866, .336)], .005, GOLD, 5)
    # Ivory worktop with a brass nosing.
    top = [(x, z) for x, z in ((-1.445, 0), (1.445, 0), (1.445, .25), (1.425, .325), (1.375, .375), (1.30, .394),
                               (-1.30, .394), (-1.375, .375), (-1.425, .325), (-1.445, .25))]
    k.slab((0, .9445, 0), grow(top, -.012), .025, GOLD, .006, X, Z)
    k.slab((0, .977, 0), top, .040, CREAM, .010, X, Z, face=shade(CREAM, .97), angle=30)
    # Velvet stool, pushed most of the way under.
    c = V(.05, 0, .205)
    k.lathe(c+Y*.47, [(0, -.055), (.165, -.055), (.186, -.03), (.186, .012), (.165, .045), (.09, .06), (0, .062)],
            [INK, GOLD, cloth(VELVET, .8), cloth(VELVET), cloth(VELVET, 1.1), cloth(VELVET, 1.15)], 24, angle=70)
    k.ring(c+Y*.437, .186, .008, GILT, 24, 6)
    k.lathe(c+Y*.532, [(.018, 0), (.012, .006), (0, .007)], GILT, 8)
    for i in range(4):
        a = pi/4+i*pi/2
        u = V(cos(a), 0, sin(a))
        k.tube([c+u*.135+Y*.415, c+u*.15+Y*.2, c+u*.174+Y*.012], [.013, .010, .008], GOLD, 7)
    k.ring(c+Y*.16, .150, .006, GILT, 20, 5)
    return k


def dressing_mirror():
    # COLOR.r is 1 at the frame and 0 inside: the shader puts the lamp glow there.
    k = Kit()
    inner = [(x, y+1.91) for x, y in rounded(1.50, 1.14, (.26, .26, .05, .05), 7)]
    edge = [V(x, y, .080) for x, y in MIRROR]
    middle = [V(x, y, .080) for x, y in inner]
    n = len(edge)
    faces = [(i, (i+1) % n, n+(i+1) % n, n+i) for i in range(n)]+[tuple(range(n, n*2))]
    k.part(edge+middle, faces, np.array([V(1, 1, 1, 1)]*n+[V(0, 0, 0, 1)]*n), toward=Z)
    return k


def bottle(k, at, r, h, paint, kind=0):
    at = np.asarray(at, float)
    if kind == 0:       # Faceted flask with a round stopper.
        k.lathe(at, [(r*.8, 0), (r, r*.25), (r, h*.55), (r*.35, h*.72), (r*.32, h*.80)], paint, 6, angle=20)
        k.lathe(at+Y*h*.79, [(r*.42, 0), (r*.42, h*.05), (r*.28, h*.06)], GILT, 10)
        k.ball(at+Y*h*.93, r*.42, GILT, 10, 6)
    elif kind == 1:     # Tall lacquer bottle.
        k.lathe(at, [(r*.9, 0), (r, h*.03), (r, h*.60), (r*.75, h*.70), (r*.42, h*.75), (r*.42, h*.79)], paint, 16)
        k.lathe(at+Y*h*.78, [(r*.55, 0), (r*.55, h*.20), (r*.45, h*.22), (0, h*.22)], GILT, 14)
        k.lathe(at+Y*h*.2, [(r*1.01, 0), (r*1.01, h*.25)], CREAM, 16)
    else:               # Atomiser: globe, collar and a squeeze bulb.
        k.ball(at+Y*r*.95, (r, r*.95, r), paint, 16, 9)
        k.lathe(at+Y*r*1.75, [(r*.4, 0), (r*.4, r*.25), (r*.25, r*.35), (r*.25, r*.6), (0, r*.62)], GILT, 12)
        k.tube([at+Y*r*2.12, at+V(r*.6, r*2.25, r*.1), at+V(r*1.2, r*1.7, r*.25)], r*.07, GOLD, 6)
        k.ball(at+V(r*1.45, r*1.35, r*.3), (r*.36, r*.46, r*.36), cloth(VELVET, 1.3), 10, 7)


def lipstick(k, at, paint, tilt=0.0):
    k.lathe(at, [(.013, 0), (.013, .034), (.0105, .036), (.0105, .052)], [INK, GILT, GILT], 10)
    k.lathe(np.asarray(at, float)+Y*.052, [(.0085, 0), (.0085, .02), (.004, .032), (0, .033)], paint, 10)


def powder(k, at, paint):
    at = np.asarray(at, float)
    k.lathe(at, [(.07, 0), (.074, .008), (.074, .036), (.069, .041), (.0, .041)], [GOLD, paint, GILT, CREAM], 20)
    k.lathe(at+V(.05, .006, .072), [(.071, -.008), (.075, 0), (.071, .008), (0, .010)], [GOLD, paint, paint], 20,
            turn_x(1.12))
    k.ball(at+Y*.058, (.044, .024, .044), cloth(PINK*V(1, 1, 1, 0)+V(0, 0, 0, 1), .95), 12, 6)


def brushes(k, at, paint):
    at = np.asarray(at, float)
    k.lathe(at, [(.036, 0), (.040, .006), (.043, .11), (.039, .11), (.036, .03)], [GOLD, paint, GILT, INK], 16)
    for i, (lean, h) in enumerate(((.20, .20), (-.16, .23), (.05, .26), (-.24, .18), (.26, .22))):
        a = i*2.4
        d = unit(V(lean*cos(a), 1, lean*.6*sin(a)))
        p = at+Y*.04+V(.012*cos(a), 0, .012*sin(a))
        k.tube([p, p+d*(h-.05)], .0042, [GOLD, CREAM, INK, RED, TEAL][i], 6)
        k.lathe(p+d*(h-.05), [(.006, 0), (.008, .018)], GILT, 8, looking(d))
        k.lathe(p+d*(h-.032), [(.008, 0), (.014, .018), (.010, .038), (0, .046)], [CREAM, CREAM, MERLOT], 8, looking(d))


def props_wig():
    k = Kit()
    y = .997
    # A pink finger-waved bob on a stand.
    c = V(-.86, y, .20)
    k.lathe(c, [(.075, 0), (.075, .012), (.03, .024), (.024, .07), (.036, .10)], [GOLD, GILT, BRONZE, CREAM], 18)
    skin = dye("f4c69a30")
    k.ball(c+Y*.215, (.083, .118, .092), skin, 18, 12)
    def wave(j, i):
        return cloth(PINK, .70+.30*(.5+.5*cos(j*1.9)))
    rows = []
    for j in range(13):
        t = j/12
        if t < .45:
            a = pi/2*(1-t/.45)
            r, h = .108*cos(a), .245+.105*sin(a)
        else:
            q = (t-.45)/.55
            r, h = .108+.012*sin(q*pi)+.006*cos(j*1.9), .245-.155*q
        rows.append([c+V(r*cos(b), h, r*1.02*sin(b)) for b in
                     [(pi/2+.62)+(tau-1.24)*i/22 for i in range(23)]])
    k.loft(rows, wave, closed=False, caps=False, angle=80, sheet=True)
    k.loft([r[::-1] for r in [[p+(c+Y*.2-p)*.06 for p in row] for row in rows]], cloth(PINK, .45), closed=False, caps=False,
           angle=80, sheet=True)
    k.ball(c+Y*.245, (.106, .106, .107), cloth(PINK, .92), 22, 6, low=.35)
    k.tube([c+V(.113*cos(a), .282+.012*sin(a*2), .114*sin(a)) for a in np.linspace(.1, pi-.1, 14)], .007, GILT, 6)
    k.star(c+V(-.045, .287, .108), .03, .012, GILT, GOLD, unit(V(.9, 0, .43)), Y)
    brushes(k, (-.52, y, .15), PETROL)
    powder(k, (.42, y, .20), VELVET)
    bottle(k, (.80, y, .13), .040, .20, TEAL, 1)
    bottle(k, (.92, y, .19), .046, .15, OCHRE, 0)
    bottle(k, (1.10, y, .16), .050, .15, VELVET, 2)
    for i, p in enumerate((RED, VELVET)):
        lipstick(k, (.62+.05*i, y, .25-.03*i), p)
    return k


def props_hat():
    k = Kit()
    y = .997
    # Silk top hat, gloves and a cane rest beside the scent bottles.
    c = V(.84, y, .195)
    k.lathe(c, [(.105, .012), (.150, .010), (.168, .024), (.166, .032), (.148, .020), (.106, .022), (.102, .10), (.112, .20),
                (.110, .212), (0, .214)], cloth(INK, 1.5), 28, angle=50, squash=.92)
    k.lathe(c, [(.1085, .022), (.1065, .062)], [cloth(VELVET, 1.2)], 28, squash=.92)
    k.star(c+V(.03, .043, .100), .026, .010, GILT, GOLD)
    k.ball(c+V(-.03, .24, .0), (.02, .02, .02), GILT, 8, 5)
    bottle(k, (-.95, y, .14), .046, .17, VELVET, 0)
    bottle(k, (-.80, y, .20), .052, .15, TEAL, 2)
    bottle(k, (-1.13, y, .20), .036, .18, OCHRE, 1)
    powder(k, (-.45, y, .20), TEAL)
    brushes(k, (.36, y, .14), VELVET)
    for i, p in enumerate((RED, dye("d3357030"), MERLOT)):
        lipstick(k, (-.16+.055*i, y, .27+.012*(i % 2)), p)
    # Hand mirror, lying flat.
    k.rim((.12, y+.004, .26), circle(.052, 20), [(-.006, .010), (0, .014), (.008, .006), (.008, -.004)], GILT, X, -Z)
    k.flat((.12, y+.013, .26), circle(.047, 20), CHROME, X, -Z)
    k.tube([(.172, y+.009, .26), (.21, y+.009, .262), (.275, y+.009, .266)], [.007, .006, .009], GILT, 7)
    return k


def props_roses():
    k = Kit()
    y = .997
    # Opening-night roses in a fluted vase, a jewel case and a telegram.
    c = V(.92, y, .19)
    k.lathe(c, [(.045, 0), (.05, .008), (.034, .03), (.062, .13), (.05, .185), (.066, .215), (.058, .215), (.04, .18)],
            [GOLD, GOLD, TEAL, TEAL, TEAL, GILT, INK], 18, angle=60)
    leaf = dye("2c7a4a30")
    for i in range(9):
        a = i*2.4
        r = .028+.034*sqrt(i)
        p = c+V(r*cos(a), .335-.07*(r/.12)**2+.012*(i % 3), min(r*.75*sin(a), .13))
        k.tube([c+Y*.19, (c+Y*.27+p)/2, p-Y*.02], .004, leaf, 5)
        for j, (s, q) in enumerate(((1, .72), (.74, .95), (.45, 1.2))):
            axes = turn_y(a+j) @ turn_x(.18*sin(i+j))
            k.lathe(p+Y*(.006*j), [(0, -.03*s), (.024*s, -.018*s), (.036*s, .008), (.026*s, .024+.004*j), (.018*s, .012)],
                    cloth(RED if i % 3 else VELVET, q), 7, axes, angle=70)
        if i % 2:
            d = unit(V(cos(a+.6), .35, .7*sin(a+.6)))
            q = c+Y*.24+d*.05
            side = unit(np.cross(d, Y))
            k.part([q, q+d*.04+side*.022+Y*.006, q+d*.09, q+d*.04-side*.022+Y*.006, q+d*.045-Y*.005],
                   [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (0, 3, 2, 1)], leaf)
    # Jewel case, lid propped open on pearls.
    j = V(-.86, y, .19)
    k.box(j+Y*.042, (.24, .084, .15), MERLOT, .010)
    k.box(j+Y*.079, (.246, .012, .156), GOLD, .004)
    k.box(j+Y*.0845, (.21, .004, .12), cloth(VELVET, 1.1), 0)
    lid = turn_x(-1.15)
    k.box(j+V(0, .144, -.095), (.24, .03, .15), MERLOT, .010, lid)
    k.box(j+V(0, .144, -.095)+lid @ V(0, -.016, 0), (.21, .004, .12), cloth(VELVET, 1.1), 0, lid)
    for i in range(16):
        t = i/15
        k.ball(j+V(-.07+.17*t, .094+.012*sin(t*9), .03+.045*sin(t*6)), .0095, CREAM, 6, 4)
    k.ball(j+V(.05, .098, -.02), (.016, .014, .016), dye("28c6c0cf"), 6, 4)
    bottle(k, (-.52, y, .15), .044, .17, OCHRE, 2)
    bottle(k, (-.38, y, .20), .040, .15, VELVET, 0)
    powder(k, (.44, y, .20), PETROL)
    brushes(k, (.62, y, .13), TEAL)
    lipstick(k, (.27, y, .25), RED)
    # Telegram tucked under the lipstick tray.
    k.box((.02, y+.003, .24), (.19, .004, .12), CREAM, 0, turn_y(.22))
    k.box((.02, y+.0055, .215), (.13, .001, .010), RED, 0, turn_y(.22))
    return k


# ---------------------------------------------------------------- 12 grandstand
def seat(paint):
    """One chair and its right-hand standard. The aisle end gets a SeatEnd."""
    k = Kit()
    cols, rows = 10, 3
    back = V(0, 0, -.075)
    def front(i, j):
        u, t = i/cols*2-1, j/rows
        top = .985-.115*u*u
        y = .40+(top-.40)*t
        z = -.165-.15*t+.050*u*u*(1-.3*t)-.018*(i % 2)
        return V(u*(.272+.022*sin(t*pi)), y, z)
    face = [[front(i, j) for i in range(cols+1)] for j in range(rows+1)]
    k.loft(face, lambda j, i: cloth(paint, (.66 if i % 2 else 1.10)*(.72+.34*j/rows)), closed=False, caps=False,
           angle=75, sheet=True)
    rear = [[p+back*(1-.35*j/rows)*(1-.25*abs(i/cols*2-1)) for i, p in enumerate(row)] for j, row in ((0, face[0]), (rows, face[-1]))]
    k.loft([r[::-1] for r in rear], shade(INK, 1.25), closed=False, caps=False, angle=60, sheet=True)
    k.loft([face[-1], rear[-1]], GOLD, closed=False, caps=False, angle=60, sheet=True)
    for i, flip in ((0, False), (cols, True)):
        ring = [row[i] for row in face]+[rear[1][i], rear[0][i]]
        k.part(ring[::-1] if flip else ring, [tuple(range(len(ring)))], BRONZE, sheet=True)
    # Crowned cushion with a rolled front edge.
    section = [(-.20, .33), (-.20, .405), (-.02, .435), (.15, .440), (.215, .415), (.232, .375), (.205, .325)]
    rings = []
    for x, s in ((-.27, .90), (-.20, 1), (.20, 1), (.27, .90)):
        rings.append([V(x, .37+(y-.37)*s, z*(.97 if abs(x) > .22 else 1)) for z, y in section])
    k.loft(rings, lambda j, i: cloth(paint, [.45, .85, 1.12, 1.15, 1.0, .75, .40][i]), angle=62)
    standard(k, .345)
    return k


def standard(k, x):
    outline = [(.17, 0), (.17, .035), (.075, .06), (.055, .30), (.13, .43), (.205, .50), (.205, .57),
               (-.25, .57), (-.25, .47), (-.135, .32), (-.115, .06), (-.20, .035), (-.20, 0)]
    k.slab((x, 0, 0), [(-z, y) for z, y in outline], .036, INK, 0, -Z, Y, edge=BRONZE, angle=30)
    k.box((x, .592, -.018), (.062, .044, .455), GOLD, 0)


def seat_end():
    k = Kit()
    standard(k, 0)
    return k


# ---------------------------------------------------------------- 13 curtains
def curtain():
    """The stage-right curtain in hall coordinates, tied back over the riser deck."""
    k = Kit()
    pleats, across, tie = 9, 72, 1.93
    def section(u, v):
        """u runs from the scene dock to the free edge, v from the arch to the deck."""
        if u < .10:
            top = V(6.40+2.1*u, 3.22)
        else:
            a = pi-(u-.10)/.90*1.385
            top = V(9.48+2.904*cos(a), 3.20+1.58*sin(a))
        knot = V(6.315+.265*u, tie)
        c1 = V(6.40+1.32*u, 3.0+.86*u)
        c2 = V(6.31+.31*u, 2.45+.30*u)
        split = .74
        if v < split:
            t = v/split
            p = top*(1-t)**3+c1*3*t*(1-t)**2+c2*3*t*t*(1-t)+knot*t**3
            deep = .088*(1-t)+.046*t
        else:
            t = (v-split)/(1-split)
            hem = V(6.205+.425*u, 1.052)
            flare = 1-(1-t)**2
            p = V(knot[0]+(hem[0]-knot[0])*flare, knot[1]+(hem[1]-knot[1])*t)
            deep = .046+.034*flare
        phase = tau*pleats*u+.35*sin(3.1*v)
        wave = cos(phase)
        z = -10.60+deep*wave*(1 if wave < 0 else .86)+.018*sin(5*u+4*v)
        return V(p[0]+.006*sin(phase), p[1], z), wave
    rows = [0, .07, .15, .24, .33, .42, .51, .59, .66, .71, .74, .77, .82, .88, .94, .975, 1]
    grid = [[section(i/across, v) for i in range(across+1)] for v in rows]
    def paint(j, i):
        wave, v = grid[j][i][1], rows[j]
        if v >= .975 or i >= across-1:
            return shade(GOLD, .78+.22*wave)
        base = mix(MERLOT, VELVET, .55+.45*wave)
        return cloth(base, (.74+.34*wave)*(1-.38*np.exp(-((v-.74)/.05)**2)))
    sheet = [[p for p, _ in row] for row in grid]
    # Rows run downward, so reverse them to face the house.
    k.loft(sheet[::-1], lambda j, i: paint(len(rows)-1-j, i), closed=False, caps=False, angle=80, sheet=True)
    lining = [[p-Z*.016 for p in row[::2]] for row in sheet]
    k.loft(lining, lambda j, i: cloth(MERLOT, .62-.22*grid[j][i*2][1]), closed=False, caps=False, angle=80, sheet=True)
    # Twisted cord round the waist, a hook on the pilaster and one long tassel.
    waist = V(6.452, tie, -10.60)
    for q in (0, pi):
        path = []
        for i in range(40):
            a = tau*i/40
            w = 9*a+q
            r = .010*cos(w)
            path.append(waist+V((.158+r)*cos(a), .012*sin(w)+.030*cos(a), (.078+r)*sin(a)))
        k.tube(path, .0125, GILT if q else GOLD, 5, True)
    knot = waist+V(.06, .018, .092)
    k.ball(knot, .030, GILT, 10, 7)
    k.tube([knot, knot+V(.012, -.07, .012), knot+V(.010, -.15, .010)], .009, GOLD, 6)
    head = knot+V(.010, -.15, .010)
    k.lathe(head, [(0, .012), (.026, 0), (.034, -.026), (.022, -.050), (.028, -.056), (.028, -.066), (.022, -.070)],
            [GILT, GOLD, GOLD, GILT, GILT, BRONZE], 14, angle=60)
    fringe = [[head+V(r*cos(tau*i/20)*(1.10 if i % 2 else .90), y, r*sin(tau*i/20)*(1.10 if i % 2 else .90)) for i in range(20)]
              for r, y in ((.022, -.068), (.030, -.12), (.036, -.24))]
    k.loft(fringe, lambda j, i: shade(GOLD, .70 if i % 2 == 0 else 1.05), angle=30)
    hook = V(6.32, tie+.05, -10.855)
    k.lathe(hook, [(.034, 0), (.034, .008), (.012, .016), (.012, .10)], GILT, 12, FRONT)
    k.tube([hook+Z*.10, hook+V(.02, -.012, .13), waist+V(-.158, -.03, 0)], .010, GOLD, 6)
    return k


def mirrored(k):
    m = Kit()
    m.position = [p*V(-1, 1, 1) for p in k.position]
    m.normal = [n*V(-1, 1, 1) for n in k.normal]
    m.colour, m.sizes = k.colour, k.sizes
    at = 0
    order = []
    for s in k.sizes:
        order += list(range(at, at+s))[::-1]
        at += s
    m.position = [m.position[i] for i in order]
    m.normal = [m.normal[i] for i in order]
    m.colour = [k.colour[i] for i in order]
    return m


# ---------------------------------------------------------------- 53 stage gear
def speaker(k, at, r, axes, tint=SLATE):
    k.lathe(at, [(r, 0), (r*1.02, r*.05), (r*.90, r*.05), (r*.84, -r*.02), (r*.40, -r*.22), (r*.36, -r*.14), (0, -r*.06)],
            [GOLD, STEEL, BLACK, shade(tint, .55), shade(tint, .8), shade(tint, 1.25)], 20, axes, angle=50)


def monitor():
    k = Kit()
    coat = shade(INK, 1.25)
    # Side section: the grille leans back toward the performer's eye line.
    side = [(-.215, 0), (.215, 0), (.215, .075), (.045, .325), (-.13, .325), (-.215, .20)]
    k.slab((0, .012, 0), [(-z, y) for z, y in side], .668, coat, .010, -Z, Y)
    for s in SIDES:
        k.slab((s*.345, .012, 0), grow([(-z, y) for z, y in side][::-1], .008), .024, coat, .007, -Z, Y, edge=GOLD)
        k.slab((s*.352, .165, -.05), rounded(.13, .06, .028, 4), .016, BLACK, .004, -Z, Y)
        for z in (-.17, .17):
            k.lathe((s*.29, -.004, z), [(.022, 0), (.022, .018)], BLACK, 10)
    lean = unit(V(0, .25, -.17))       # Up the grille.
    out = np.cross(X, lean)
    axes = np.column_stack([X, out, -lean])
    mid = V(0, .212, .130)
    k.slab(mid+out*.004, rounded(.62, .272, .03, 3), .014, BLACK, .004, X, lean, edge=GOLD)
    speaker(k, mid+out*.014+X*-.155-lean*.0, .112, axes)
    k.slab(mid+out*.012+X*.165+lean*.030, rounded(.20, .13, .02, 2), .010, shade(SLATE, .8), .004, X, lean)
    k.slab(mid+out*.0145+X*.165+lean*.030, rounded(.145, .08, .035, 3), .010, BLACK, .002, X, lean)
    for i in range(9):
        y = (i-4)*.029
        k.box(mid+out*.024+lean*y, (.596, .0055, .005), shade(SLATE, .9), 0, np.column_stack([X, lean, out]))
    k.box(mid+out*.024, (.012, .262, .007), GOLD, .002, np.column_stack([X, lean, out]))
    k.slab(mid+out*.026+X*.205-lean*.085, rounded(.13, .034, .008, 2), .006, GILT, .002, X, lean)
    k.slab(mid+out*.0295+X*.205-lean*.085, rounded(.115, .022, .005, 2), .002, MERLOT, 0, X, lean)
    k.lathe(mid+out*.027+X*.115-lean*.085, [(.009, 0), (.009, .004), (0, .007)], CYAN, 8, axes)
    return k


def amplifier():
    """Half stack, 1.105 x 1.335 x .605."""
    k = Kit()
    hide = shade(NAVY, .72)
    for w, d, lo, hi in ((1.08, .585, .075, .945), (1.03, .47, .962, 1.30)):
        k.slab((0, (lo+hi)/2, -.292+d/2), rounded(w, hi-lo, .035, 3), d, hide, .012, face=BLACK)
    # Four twelve-inch drivers glow faintly behind the woven cloth.
    front = .293
    k.slab((0, .51, front-.004), rounded(.98, .77, .02, 2), .012, MERLOT, .003, face=dye("4a182f30"))
    for s in SIDES:
        for t in SIDES:
            c = V(s*.235, .51+t*.185, front+.003)
            k.lathe(c, [(.166, 0), (.160, .006), (.150, .002), (.062, -.0005), (.055, .006), (0, .010)],
                    [BRONZE, shade(MERLOT, .7), shade(MERLOT, 1.0), shade(PLUM, 1.2), shade(PLUM, 1.5)], 24, FRONT)
    for i in range(15):
        k.box(((i-7)*.0645, .51, front+.013), (.0045, .75, .003), shade(BRONZE, .75), 0)
    for i in range(11):
        k.box((0, .51+(i-5)*.0685, front+.013), (.96, .0045, .003), shade(BRONZE, .75), 0)
    k.rim((0, .51, front), rounded(.98, .77, .02, 2), [(-.006, .012), (.004, .017), (.016, .012), (.02, 0)], GILT)
    # Script plate.
    k.slab((-.30, .84, front+.02), rounded(.24, .052, .022, 3), .012, GILT, .004)
    k.slab((-.30, .84, front+.0275), rounded(.215, .032, .014, 3), .002, INK, 0)
    k.star((-.30, .84, front+.0285), .014, .005, GILT, GOLD)
    # Head: grille, control strip, knobs and a jewel lamp.
    f = .178
    k.slab((0, 1.185, f), rounded(.93, .125, .016, 2), .012, dye("4a182f30"), .003)
    for i in range(23):
        k.box(((i-11)*.040, 1.185, f+.009), (.004, .115, .004), shade(BRONZE, .8), 0)
    k.slab((0, 1.045, f+.002), rounded(.93, .098, .012, 2), .016, GOLD, .004, face=GILT)
    for i in range(7):
        c = V(-.36+.092*i, 1.045, f+.010)
        k.lathe(c, [(.027, 0), (.027, .006), (.020, .010), (.018, .030), (0, .033)], [STEEL, BLACK, BLACK, SLATE], 12, FRONT)
        a = -.9+.31*i
        k.box(c+V(.011*sin(a), .011*cos(a), .034), (.003, .014, .002), CREAM, 0, turn_z(-a))
    k.lathe((.345, 1.045, f+.010), [(.022, 0), (.022, .008), (.015, .010)], STEEL, 12, FRONT)
    k.ball((.345, 1.045, f+.018), (.015, .015, .012), PINK, 10, 6)
    for x in (.405, .435):
        k.box((x, 1.045, f+.017), (.012, .036, .018), CHROME, .003, turn_x(.3))
    k.rim((0, 1.13, f-.004), rounded(.95, .27, .02, 2), [(-.004, .010), (.004, .015), (.014, .010), (.017, 0)], GILT)
    # Strap handle, nickel corners and castors.
    k.tube([(-.16, 1.302, -.05), (-.13, 1.332, -.05), (.13, 1.332, -.05), (.16, 1.302, -.05)], .012, BLACK, 8)
    for s in SIDES:
        k.box((s*.165, 1.305, -.05), (.05, .012, .04), STEEL, .004)
        for y, d, w in ((.075+.03, .585, 1.08), (.945-.03, .585, 1.08), (.962+.03, .47, 1.03), (1.30-.03, .47, 1.03)):
            k.box((s*(w/2-.026), y, -.292+d-.026), (.062, .066, .062), STEEL, .016)
        for z in (-.19, .19):
            k.lathe((s*.43-.017, .036, z), [(.036, 0), (.036, .034), (.026, .036), (0, .036)], [BLACK, STEEL, STEEL], 14, SIDE)
            k.box((s*.43, .064, z), (.05, .026, .05), STEEL, .006)
    return k


def road_case():
    """Touring case, 1.291 x .758 x .656, with a lift-off lid."""
    k = Kit()
    w, h, d = 1.26, .665, .625
    base = .092
    skin = VELVET
    split = base+.475
    for lo, hi in ((base, split-.006), (split+.006, base+h)):
        k.box((0, (lo+hi)/2, 0), (w, hi-lo, d), skin, .004)
    alu = STEEL
    for y in (base+.012, split-.020, split+.020, base+h-.012):
        k.box((0, y, d/2), (w+.012, .030, .016), alu, .005)
        for s in SIDES:
            k.box((s*w/2, y, 0), (.016, .030, d+.012), alu, .005)
    for s in SIDES:
        for t in SIDES:
            k.box((s*(w/2-.003), base+h/2, t*(d/2-.003)), (.034, h, .034), alu, .008)
        k.box((s*(w/2-.010), base+h, 0), (.034, .016, d), alu, .005)
        for y in (base+.008, base+h-.008):
            k.ball((s*(w/2-.002), y, d/2-.002), .032, CHROME, 12, 8)
    k.box((0, base+h, d/2-.010), (w, .016, .034), alu, .005)
    # Butterfly latches, sprung handles and a stencilled star.
    for s in SIDES:
        c = V(s*.43, split, d/2+.006)
        k.slab(c, rounded(.115, .135, .012, 2), .012, STEEL, .004)
        k.slab(c+Z*.006, rounded(.088, .105, .010, 2), .006, BLACK, .002)
        k.lathe(c+Z*.008, [(.026, 0), (.026, .008), (0, .010)], CHROME, 12, FRONT)
        k.slab(c+Z*.020, [(-.036, -.013), (-.010, -.006), (.010, -.006), (.036, -.013), (.036, .013), (.010, .006), (-.010, .006), (-.036, .013)],
               .007, GILT, .002)
        for q in SIDES:
            c = V(s*(w/2+.002), base+.27, q*.0)
        k.slab(c, rounded(.18, .115, .014, 2), .014, STEEL, .004, -Z*s, Y)
        k.slab(c+X*s*.006, rounded(.15, .085, .010, 2), .006, BLACK, .001, -Z*s, Y)
        k.tube([c+V(s*.02, .012, -.055), c+V(s*.026, -.012, -.04), c+V(s*.026, -.012, .04), c+V(s*.02, .012, .055)], .009, CHROME, 7)
        for z in SIDES:
            k.lathe((s*.50-.018, .042, z*.21), [(.042, 0), (.042, .036), (.03, .038), (0, .038)], [BLACK, STEEL, STEEL], 14, SIDE)
            k.box((s*.50, .080, z*.21), (.075, .026, .085), STEEL, .006)
    k.flat((0, base+.235, d/2+.0015), circle(.135, 28), CREAM)
    k.flat((0, base+.235, d/2+.003), circle(.122, 28), shade(VELVET, .72))
    k.flat((0, base+.235, d/2+.0045), star_outline(.100), CREAM)
    for s in SIDES:
        for i in range(3):
            k.flat((s*(.225+.02*i), base+.235+(i-1)*.045, d/2+.002), rounded(.12, .014, 0), CREAM)
    return k


def mic_stand():
    k = Kit()
    k.lathe((0, 0, 0), [(.185, 0), (.19, .008), (.19, .020), (.15, .034), (.05, .046), (.034, .07), (0, .07)],
            [BLACK, GOLD, shade(INK, 1.4), shade(INK, 1.4), BLACK, BLACK], 32)
    k.tube([(0, .06, 0), (0, .92, 0)], .0155, CHROME, 12)
    k.lathe((0, .90, 0), [(.0155, 0), (.024, .008), (.024, .075), (.017, .085)], [GOLD, BLACK, GOLD], 12)
    k.tube([(0, .97, 0), (0, 1.52, 0)], .0115, CHROME, 12)
    d = unit(V(-.61, .50, 0))
    pivot = V(0, 1.53, 0)
    k.lathe(pivot-Z*.026, [(.026, 0), (.030, .006), (.030, .046), (.026, .052), (0, .052)], [GOLD, BLACK, GOLD, GOLD], 14, FRONT)
    k.lathe(pivot+Z*.026, [(.010, 0), (.010, .012), (.022, .014), (.022, .026), (0, .028)], GILT, 8, FRONT, angle=20)
    a, b = pivot-d*.23, pivot+d*.52
    k.tube([a, b], .0095, CHROME, 10)
    k.lathe(a-d*.085, [(0, 0), (.024, .004), (.030, .016), (.030, .085), (.024, .097), (0, .10)], [GOLD, GOLD, BLACK, GOLD, GOLD], 14, looking(d))
    m = unit(V(-1, .18, .30))
    clip = b+m*.02
    k.lathe(b-d*.012, [(.013, 0), (.013, .028), (.008, .032)], BLACK, 10, looking(d))
    k.lathe(clip-m*.03, [(.023, 0), (.026, .055)], BLACK, 12, looking(m))
    k.lathe(clip-m*.10, [(0, 0), (.014, .002), (.017, .02), (.023, .17), (.031, .178), (.034, .186), (.034, .196)],
            [BLACK, GOLD, shade(INK, 1.5), GILT, GILT, GILT], 16, looking(m))
    mesh = clip+m*.125
    def weave(j, i):
        return shade(STEEL, .62 if (i+j) % 2 else 1.10)
    axes = looking(m)
    rows = [[mesh+axes @ V(.041*cos(t)*cos(tau*i/20), .043*sin(t)+.005, .041*cos(t)*sin(tau*i/20)) for i in range(20)]
            for t in np.linspace(-.75, pi/2-.02, 11)]
    k.loft(rows, weave, angle=80)
    k.lathe(mesh, [(.0415, 0), (.0435, .003), (.0435, .009), (.0415, .012)], GILT, 20, axes)
    # The lead leaves the butt, hangs once and is clipped down the stand.
    end = clip-m*.10
    k.tube([end, end-m*.035-Y*.02, V(-.29, 1.62, .06), V(-.12, 1.38, .06), V(-.026, 1.30, .024), V(-.020, .7, .020), V(-.024, .12, .022),
            V(-.09, .055, .05), V(-.205, .006, .07), V(-.31, .006, .02), V(-.36, .006, -.09)], .0052, BLACK, 6)
    for y in (1.28, .60):
        k.lathe((0, y, 0), [(.0185, 0), (.0185, .016)], VELVET, 10)
    return k


# ---------------------------------------------------------------- 54 pit bay
def wrench(k, at, length, size, paint=CHROME):
    """Combination spanner hung by its ring."""
    at = np.asarray(at, float)
    k.lathe(at, [(size*.52, -.006), (size, -.008), (size*1.04, 0), (size, .008), (size*.52, .006), (size*.52, -.006)], paint, 14, FRONT)
    y = -length
    k.slab(at+Y*(y/2), [(-size*.34, y/2+size*.4), (size*.34, y/2+size*.4), (size*.26, 0), (size*.40, -y/2-size*.8), (-size*.40, -y/2-size*.8), (-size*.26, 0)],
           .010, paint, .003)
    a = [(size*1.12*cos(t), size*1.05*sin(t)) for t in np.linspace(-.95, pi+.95, 12)]
    jaw = a+[(-size*.45, -size*.95), (-size*.42, -.1*size), (0, size*.18), (size*.42, -.1*size), (size*.45, -size*.95)]
    k.slab(at+Y*y, jaw, .014, paint, .003)


def pit_bay():
    """Tool chest and lamp-lit pegboard. Floor of the lift is y = 0, +Z faces the kart."""
    k = Kit()
    red = shade(RED, .92)
    # Rolling chest.
    c = V(0, 0, .30)
    for s in SIDES:
        for z in SIDES:
            k.lathe(c+V(s*.50-.016, .046, z*.145), [(.046, 0), (.046, .032), (.032, .034), (0, .034)], [BLACK, STEEL, STEEL], 14, SIDE)
            k.box(c+V(s*.50, .096, z*.145), (.06, .016, .07), STEEL, .004)
    k.slab(c+Y*.47, rounded(1.22, .74, .03, 3), .43, red, .010)
    k.box(c+V(0, .855, 0), (1.27, .035, .475), INK, .010)
    k.box(c+V(0, .878, 0), (1.25, .016, .455), SLATE, .006)
    f = c+Z*.217
    def drawer(x, y, w, h):
        k.slab(f+V(x, y, .006), rounded(w, h, .010, 1), .016, shade(RED, 1.02), .005)
        k.slab(f+V(x, y+h/2-.024, .020), rounded(w-.05, .020, .008, 1), .018, STEEL, .005)
        k.box(f+V(x, y+h/2-.041, .017), (w-.07, .012, .006), shade(MERLOT, .7), 0)
    for i, h in enumerate((.19, .15, .11, .11, .086)):
        y = .115+sum((.19, .15, .11, .11, .086)[:i])+h/2+.008*i
        drawer(-.20, y, .76, h)
    for i, h in enumerate((.33, .17, .17)):
        y = .115+sum((.33, .17, .17)[:i])+h/2+.004*i
        drawer(.395, y, .39, h)
    k.flat(f+V(.395, .245, .0148), circle(.075, 20), CREAM)
    k.flat(f+V(.395, .245, .0158), star_outline(.062), MERLOT)
    for s in SIDES:
        k.tube([c+V(s*.612, .70, -.14), c+V(s*.655, .70, -.14), c+V(s*.655, .70, .14), c+V(s*.612, .70, .14)], .011, CHROME, 8)
    # Frame and pegboard, clear of the timing tower behind it.
    for s in SIDES:
        k.box((s*.70, 1.02, .028), (.05, 2.04, .055), BRONZE, .010)
        k.box((s*.70, .012, .06), (.10, .024, .15), GOLD, .008)
        bolt(k, (s*.70, .024, .105), .012, UP)
    k.box((0, 1.41, .022), (1.36, 1.02, .022), shade(NAVY, .85), .005)
    k.rim((0, 1.41, .032), rounded(1.36, 1.02, .01, 1), [(-.035, .002), (-.028, .014), (-.006, .014), (0, 0)], [GOLD, GOLD, BRONZE])
    for i in range(16):
        for j in range(12):
            k.flat(((i-7.5)*.081, 1.41+(j-5.5)*.078, .0336), [(.007, 0), (0, .007), (-.007, 0), (0, -.007)], shade(INK, .45))
    face = .052
    def hook(x, y):
        k.tube([(x, y, .032), (x, y, .070), (x, y+.012, .078)], .0042, GILT, 5)
    for i in range(5):
        x, size = -.575+.098*i, .034-.0032*i
        hook(x, 1.80-size*.30)
        wrench(k, (x, 1.80-size*.75, face), .40-.043*i, size)
    # Screwdrivers and nut drivers in a rack.
    k.box((-.36, 1.225, .062), (.50, .022, .055), GOLD, .005)
    for i, paint in enumerate((OCHRE, RED, TEAL, OCHRE, VELVET, TEAL)):
        x = -.56+.08*i
        k.lathe((x, 1.238, .062), [(.010, 0), (.0165, .01), (.0135, .035), (.0175, .06), (.0175, .09), (.010, .105), (0, .106)], paint, 8, angle=50)
        k.tube([(x, 1.24, .062), (x, 1.12-.012*(i % 3), .062)], .0048, CHROME, 6)
    # Hammer, pliers, adjustable spanner and a tape measure.
    hook(.02, 1.80); hook(.10, 1.80)
    k.tube([(.06, 1.875, face+.01), (.06, 1.60, face+.01), (.06, 1.50, face+.01)], [.012, .014, .018], OCHRE, 8)
    k.lathe((-.02, 1.845, face+.01), [(0, 0), (.024, .003), (.026, .03), (.016, .038), (.016, .055)], STEEL, 12, turn_z(-pi/2))
    k.slab((.075, 1.845, face+.01), rounded(.09, .042, .008, 2), .038, STEEL, .008)
    k.slab((.145, 1.838, face+.01), [(-.03, .021), (-.03, -.018), (.03, -.030), (.026, -.012)], .026, STEEL, .005)
    for s in SIDES:
        path = [(.245+s*.006, 1.79, face), (.245+s*.016, 1.74, face), (.245+s*.036, 1.66, face), (.245+s*.030, 1.57, face)]
        k.tube(path, [.007, .012, .013, .010], [VELVET, VELVET, VELVET][0], 8)
        k.slab((.245+s*.011, 1.822, face), [(-.010, -.04), (.010, -.04), (.008, .02), (-s*.010, .046)], .014, STEEL, .003)
    k.lathe((.245, 1.785, face-.012), [(.017, 0), (.017, .022), (0, .026)], CHROME, 10, FRONT)
    hook(.245, 1.745)
    hook(.40, 1.80)
    k.slab((.40, 1.66, face), [(-.017, -.13), (.017, -.13), (.012, .08), (-.012, .08)], .014, CHROME, .004)
    k.slab((.40, 1.79, face), [(-.03, -.05), (.03, -.05), (.034, .02), (.046, .055), (.022, .062), (.012, .016), (-.012, .014), (-.010, .055), (-.034, .05)],
           .02, CHROME, .004)
    # A spare steering wheel and a coil of air line.
    w = V(.545, 1.715, .060)
    hook(.545, 1.80)
    k.ring(w, .088, .0115, BLACK, 24, 8, FRONT)
    for i in range(3):
        a = pi/2+tau*i/3
        k.bar(w, w+V(cos(a), sin(a), 0)*.082, .015, STEEL, .008)
    k.lathe(w-Z*.006, [(.024, 0), (.024, .016), (0, .020)], RED, 12, FRONT)
    q = V(.42, 1.27, .055)
    hook(.42, 1.36)
    coil = [q+V((.088+.007*sin(a*2.7))*cos(a), (.100+.006*cos(a*1.9))*sin(a), .010*(a/tau)) for a in np.linspace(0, tau*3, 48)]
    k.tube(coil+[q+V(.12, -.11, .045)], .0075, CYAN*V(.9, .8, .75, 0)+V(0, 0, 0, 0x30/255), 6)
    k.lathe(q+V(.12, -.15, .045), [(.007, 0), (.012, .012), (.012, .042)], GILT, 8)
    # Pelmet with its strip lamp.
    k.slab((0, 1.985, .125), rounded(1.50, .085, .02, 3), .26, GOLD, .014, edge=GILT)
    k.box((0, 1.936, .165), (1.34, .020, .085), BULB, .008)
    for s in SIDES:
        k.bar((s*.70, 1.76, .05), (s*.70, 1.945, .20), .022, GOLD)
    # On the bench: helmet, oil can, a clamp lamp and a folded cloth.
    top = c[1]+.886
    h = V(-.33, top, .32)
    k.ball(h+Y*.128, (.125, .135, .140), lambda t: CREAM, 20, 12, low=-.88)
    k.lathe(h+Y*.004, [(.075, 0), (.098, .004), (.098, .022), (.088, .030)], INK, 20)
    visor = []
    for j in range(5):
        t = -.28+.60*j/4
        visor.append([h+Y*.128+V(.129*cos(t)*cos(a), .139*sin(t), .145*cos(t)*sin(a)) for a in np.linspace(.30, pi-.30, 14)])
    k.loft(visor[::-1], LACQUER, closed=False, caps=False, angle=80, sheet=True)
    for dx in (-.028, .028):
        stripe = [[h+Y*.128+V(dx+q, .1385*sin(t), .1435*cos(t))*V(1, 1, 1) for q in (-.012, .012)] for t in np.linspace(.36, 2.6, 12)]
        k.loft([[V(p[0], p[1]*1.0, p[2]) for p in r] for r in stripe], RED, closed=False, caps=False, angle=80, sheet=True)
    for s in SIDES:
        k.lathe(h+V(s*.122, .125, .03), [(.020, 0), (.020, .006), (0, .009)], GILT, 10, SIDE if s < 0 else SIDE @ turn_x(pi))
    o = V(.03, top, .30)
    k.lathe(o, [(.055, 0), (.058, .006), (.058, .085), (.018, .125), (.013, .14)], [GOLD, TEAL, TEAL, GILT], 18, angle=30)
    k.tube([o+Y*.13, o+V(.05, .20, .02), o+V(.13, .245, .05)], [.010, .006, .003], GILT, 8)
    k.tube([o+V(-.055, .075, 0), o+V(-.10, .07, 0), o+V(-.095, .02, 0), o+V(-.057, .015, 0)], .006, GILT, 6)
    for i in range(3):
        k.box(V(.26, top+.010+.014*i, .30), (.17-.008*i, .013, .12-.006*i), cloth(OCHRE, .95-.12*(i % 2)), .005, turn_y(.18))
    b = V(.50, top, .22)
    k.lathe(b, [(.062, 0), (.066, .006), (.05, .02), (.012, .026), (0, .026)], INK, 18)
    e1, e2 = b+V(-.02, .22, .03), b+V(.05, .36, .10)
    k.bar(b+Y*.02, e1, .011, GILT)
    k.bar(e1, e2, .011, GILT)
    for p in (e1, e2):
        k.lathe(p-Z*.012, [(.015, 0), (.015, .024), (0, .026)], STEEL, 10, FRONT)
    d = unit(V(-.35, -.75, .45))
    ax = looking(d)
    k.lathe(e2, [(.014, -.03), (.022, 0), (.060, .075), (.056, .075), (.018, .008)], [RED, RED, GILT, CREAM], 18, ax, angle=30)
    k.ball(e2+d*.052, .026, WARM*.35+HOT*.65, 10, 7)
    return k


def charging_post():
    """The garage charger's post on its own, without the drive-through frame."""
    k = Kit()
    k.box((0, .05, 0), (.46, .10, .46), INK, .03)
    k.box((0, .115, 0), (.40, .035, .42), GOLD, .010)
    k.slab((0, .66, 0), rounded(.37, 1.06, .085, 4), .40, OCHRE, .045, angle=60)
    k.box((0, 1.20, 0), (.20, .03, .20), GILT, .010)
    k.globe((0, 1.265, 0), .062, HOT, WARM)
    for s in SIDES:
        k.slab((0, .82, s*.205), rounded(.292, .46, .045, 3), .026, INK, .010, X*s, Y)
        k.rim((0, .82, s*.217), rounded(.262, .43, .035, 3), [(-.006, 0), (0, .005), (.006, 0)], CYAN, X*s, Y)
        k.slab((0, .84, s*.2225), [(-.053*s, .102), (.047*s, .102), (.006*s, .019), (.065*s, .019), (-.062*s, -.142), (-.033*s, -.032), (-.092*s, -.032)],
               .012, CYAN, 0, X*s, Y)
        k.box((0, .33, s*.202), (.20, .012, .012), GOLD, .003)
        k.box((0, .30, s*.202), (.20, .012, .012), GOLD, .003)
    # The lead loops to the deck and back up to its holster.
    k.lathe((-.09, .56, .20), [(.045, 0), (.045, .03), (.030, .045)], GOLD, 14, FRONT)
    bend = [V(-.09, .56, .235), V(-.10, .50, .285), V(-.10, .34, .30), V(-.12, .14, .30), V(-.20, .032, .28), V(-.31, .030, .20),
            V(-.355, .10, .12), V(-.330, .30, .08), V(-.285, .46, .07)]
    path = [bend[0]]
    for i in range(1, len(bend)-1):
        a, b, c = bend[i-1], bend[i], bend[i+1]
        path += [(a+b)/2*.5+b*.5, (b+c)/2*.5+b*.5]
    k.tube(path+[bend[-1]], .026, BLACK, 8)
    k.box((-.215, .56, .05), (.07, .20, .13), INK, .018)
    k.lathe((-.285, .455, .07), [(.034, 0), (.042, .02), (.042, .13), (.030, .15), (0, .152)], [GOLD, INK, INK, GILT], 14)
    k.lathe((-.285, .50, .07), [(.0435, 0), (.0435, .012)], CYAN, 14)
    return k


# ---------------------------------------------------------------- south wall
def south_arch():
    """Marquee arch on its own pilasters. Origin on the floor, +Z into the hall."""
    k = Kit()
    foot, spring, rx, ry = 1.19, 2.15, 2.72, 1.26
    def path(grow_by, z, n=26):
        r = [V(rx+grow_by, foot, z)]
        r += [V((rx+grow_by)*cos(pi*i/n), spring+(ry+grow_by)*sin(pi*i/n), z) for i in range(n+1)]
        return r+[V(-rx-grow_by, foot, z)]
    # A stepped section: enamel channel between two brass rolls.
    section = [(-.150, 0), (-.150, .10), (-.135, .13), (-.105, .13), (-.09, .105), (-.09, .075), (.09, .075), (.09, .105), (.105, .13), (.135, .13),
               (.150, .10), (.150, 0)]
    paints = [BRONZE, GILT, GOLD, GILT, BRONZE, MERLOT, BRONZE, GILT, GOLD, GILT, BRONZE]
    k.loft([path(o, z) for o, z in section], paints, closed=False, caps=False, angle=40, toward=Z)
    spots = [(s*rx, 1.42+.36*i) for s in SIDES for i in range(3)]
    spots += [(rx*cos(a), spring+ry*sin(a)) for a in np.linspace(.17, pi-.17, 15)]
    for x, y in spots:
        k.socketed((x, y, .075), .062, HOT, WARM, [GILT, BRONZE], FRONT)
    for s in SIDES:
        k.box((s*rx, foot-.03, .07), (.40, .07, .20), GOLD, .016)
    # Keystone star with a stepped fan.
    top = V(0, spring+ry, .06)
    for i in range(7):
        a = pi/2+(i-3)*.30
        d = V(cos(a), sin(a), 0)
        k.bar(top-Y*.04+d*.12, top-Y*.04+d*(.34-.035*abs(i-3)), .052, GILT if i % 2 else BRONZE, .05)
    k.star(top+Z*.06, .22, .10, GILT, shade(GOLD, .84), back=.06)
    return k


def wainscot():
    """One metre of enamelled dado, 1.16 m high."""
    k = Kit()
    k.box((0, .56, .02), (1.0, 1.12, .04), shade(PETROL, .72), 0)
    k.box((0, .07, .045), (1.0, .14, .09), BRONZE, .014)
    k.box((0, .155, .045), (1.0, .03, .07), GOLD, .008)
    k.box((0, 1.105, .055), (1.0, .05, .11), GOLD, .014)
    k.box((0, 1.06, .04), (1.0, .025, .06), BRONZE, .006)
    out = rounded(.80, .72, .05, 3)
    k.rim((0, .61, .04), out, [(-.045, .010), (-.030, .030), (-.008, .030), (0, 0)], [GOLD, GILT, BRONZE])
    k.slab((0, .61, .045), rounded(.70, .62, .03, 3), .022, PLUM, .010, face=shade(PLUM, 1.18))
    base = V(0, .345, .057)
    for i in range(9):
        a = pi*(i+.5)/9
        r = .30+.055*(i % 2)
        w = .046
        k.flat(base, [(.085*cos(a-w*2), .085*sin(a-w*2)), (r*cos(a-w), r*sin(a-w)), (r*cos(a+w), r*sin(a+w)), (.085*cos(a+w*2), .085*sin(a+w*2))],
               GOLD if i % 2 else BRONZE)
    k.lathe(base-Z*.001, [(.070, 0), (.066, .008), (.0, .012)], [GILT, GOLD], 16, FRONT, start=pi, end=tau)
    k.box((-.5+.018, .61, .052), (.036, .86, .024), BRONZE, .006)
    k.box((.5-.018, .61, .052), (.036, .86, .024), BRONZE, .006)
    return k


def hall_parts():
    right = curtain()
    return {"DressingTable": dressing_table(), "DressingMirror": dressing_mirror(),
            "DressingWig": props_wig(), "DressingHat": props_hat(), "DressingRoses": props_roses(),
            "CurtainRight": right, "CurtainLeft": mirrored(right),
            "Monitor": monitor(), "Amplifier": amplifier(), "RoadCase": road_case(), "MicStand": mic_stand(),
            "PitBay": pit_bay(), "ChargingPost": charging_post(),
            "SouthArch": south_arch(), "Wainscot": wainscot(), "SeatEnd": seat_end()}


def seat_parts():
    dyes = {"Velvet": VELVET, "Teal": TEAL, "Petrol": shade(PETROL, 1.25), "Merlot": shade(MERLOT, 1.25), "Slate": SLATE}
    return {f"Seat{name}": seat(paint) for name, paint in dyes.items()}


if __name__ == "__main__":
    # Name one or more files after -- to rebuild only those.
    builders = {"neon_hall_kit": hall_parts, "neon_seats": seat_parts, "neon_star_table": table_parts}
    wanted = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else builders
    for stem in wanted:
        write(OUT/f"{stem}.glb", builders[stem]())
