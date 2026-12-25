"""Ocean Terminal berth 02. Blender 5.3, append -- --proof for a temp render.

Game coordinates throughout. Origins are actual axles, drum, sole plates
and spreader contact plane. Reuse the terminal's offline mesh tools.
"""
import json
import struct
import sys
import tempfile
from math import cos, sin, pi, tau
from pathlib import Path

import bpy
from mathutils import Vector

SCRIPT = Path(__file__).resolve()
sys.dont_write_bytecode = True
sys.path.insert(0, str(SCRIPT.parent))
from hero_winter_ocean_neon_w2 import Model, finish, arc, X, Y, Z, SIDES
from prop_mesh import point

OUT = SCRIPT.parents[2] / "assets/props/minigames/ocean_freight.glb"
INK = finish("Tarred iron", "14293B", .27)
NAVY = finish("Atlantic blue", "244766", .24)
STEEL = finish("Riveted steel", "517288", .4)
SILVER = finish("Zinc", "B8D3D6", .52, .3)
CREAM = finish("Linen", "FFF0CC", .08)
GOLD = finish("Signal yellow", "FFB529", .19, .34)
OCHRE = finish("Ochre", "BE541A", .24)
RED = finish("Vermilion", "EF4935", .16, .32)
BLUE = finish("Regatta", "2678CB", .18, .33)
TEAL = finish("Lagoon", "059E94", .17, .32)
GLASS = finish("Pilothouse", "17455C", .32, .14)
LIGHT = finish("Pilot light", "FFF198", .08, .24, 1.6)
LENS = finish("Amber beacon", "FF6418", .1, .2, .9)
RUBBER = finish("Tyre", "111D2B", 0, .78)
CEDAR = finish("Iroko", "AD6138", 0, .72)
WOOD = finish("Teak", "D79454", 0, .6)
DECK = finish("Salt concrete", "819AA3", .02, .8)
PAVER = finish("Limestone", "9BB1B0", .02, .76)
ROAD = finish("Asphalt", "334958", 0, .88)
ROPE = finish("Hemp", "EFBC74", 0, .8)
RACK = (3.2, -3.2, 0)
TRACK = 8.15
RAIL = 1.06
LEADS = [(x * 1.24, z * .52) for x in SIDES for z in SIDES]


def rivet(m, at, axis=Z, r=.028, dye=SILVER):
    p = Vector(at)
    m.rod(p, p + axis * (r * .58), r, dye, r * .8, 6)


def stripe(m, center, width, length, skew, dye, u=X, v=Z):
    h, w = length / 2, width / 2
    m.prism(center, [(-w-skew, -h), (w-skew, -h), (w+skew, h), (-w+skew, h)],
            .005, dye, u, v)


def beacon(m, p):
    m.disk(p, .115, .064, INK, count=12)
    m.turn(p, [(.09, .032), (.086, .16), (.06, .186)], LENS, count=12)
    m.ring(p + Y*.064, .087, .009, GOLD, count=12)


def bridge():
    m = Model()
    # Open Warren girders with rail crowns exactly at y=4.90.
    for side in SIDES:
        z = side * RAIL
        m.box((0, 4.425, z), (16.98, .09, .20), OCHRE, 0)
        m.box((0, 4.805, z), (16.98, .09, .205), GOLD, 0)
        m.box((0, 4.875, z), (16.64, .05, .115), SILVER, 0)
        for j in range(40):
            x = (j - 20) * .42
            a, b = (4.46, 4.77) if j % 2 else (4.77, 4.46)
            m.bar((x, a, z), (x+.42, b, z), .073, GOLD, .088)
            if j % 2 == 0:
                m.box((x, 4.615, z), (.088, .33, .105), OCHRE, 0)
                m.box((x, 4.615, z + side*.067), (.139, .335, .03), GOLD, 0)
                for h in (4.51, 4.71):
                    rivet(m, (x, h, z+side*.082), side*Z)
        for end in SIDES:
            m.box((end*7.32, 4.99, z), (.17, .18, .183), RED)
            m.box((end*7.22, 5.0, z), (.05, .155, .176), RUBBER, 0)
            m.box((end*6.33, 4.61, z+side*.115), (1.33, .35, .04), NAVY)
            if side > 0:
                m.text("PORT   02", (end*6.33, 4.61, z+.135), .225, CREAM, 1.14)
    for s in SIDES:
        x = TRACK*s
        # Twin bogie frames straddle the running wheels.
        for f in SIDES:
            m.box((x+f*.18, 1.425, 0), (.106, .31, 2.87), NAVY)
            for j in range(9):
                rivet(m, (x+f*.233, 1.44, (j-4)*.30), X*f, .041)
            m.box((x, 1.49, 1.47*f), (.53, .22, .13), RUBBER)
        m.box((x, 1.65, 0), (.594, .19, 2.97), GOLD)
        for f in SIDES:
            m.bar((x, 1.72, 1.21*f), (x, 4.42, .80*f), .34, OCHRE, .29)
            for t in SIDES:
                m.bar((x+t*.17, 1.72, 1.21*f), (x+t*.17, 4.42, .80*f), .064, GOLD, .39)
            m.bar((x, 1.81, f*1.12), (x, 4.36, -f*.76), .098, NAVY)
            m.box((x, 1.836, 1.19*f), (.485, .21, .49), INK)
            m.box((x, 1.95, 1.18*f), (.50, .066, .50), CREAM)
            for j in range(5):
                rivet(m, (x, 2.1+j*.497, f*(1.308-j*.075)), f*Z, .047, INK)
        m.box((x, 4.28, 0), (.71, .20, 2.55), NAVY)
        m.box((x, 4.613, 0), (.54, .348, 1.90), GOLD)
        m.box((x, 4.91, 0), (.71, .09, 1.91), STEEL)
        for j in range(7):
            stripe(m, (x, 4.958, (j-3)*.258), .127, .655, .102, INK, Z, X)
        beacon(m, Vector((x, 4.99, .76)))
        for z in (-.235, .235):
            m.rod((x+s*.365, 1.74, z), (x+s*.365, 4.32, z), .032, GOLD)
        for j in range(9):
            m.rod((x+s*.365, 1.84+j*.296, -.23), (x+s*.365, 1.84+j*.296, .23), .023, SILVER)
    return m


def bogie():
    m = Model()
    for s in SIDES:
        p = X * (TRACK*s)
        m.disk(p, .21, .23, INK, X, 24)
        m.disk(p, .064, .49, STEEL, X, 12)
        for f in SIDES:
            m.disk(p+X*(f*.254), .055, .025, GOLD, X, 12)
    return m


def carriage():
    m = Model()
    for z in SIDES:
        m.box((0, 5.125, z*.855), (2.87, .192, .164), RED)
        m.box((0, 5.112, z*1.212), (2.67, .147, .067), NAVY)
        for x in SIDES:
            m.box((x*1.355, 5.11, z*RAIL), (.145, .184, .459), GOLD)
            m.box((x*1.24, 5.108, z*.52), (.28, .316, .249), STEEL)
            m.disk((x*1.24, 4.925, z*.52), .107, .05, INK, count=12)
            m.disk((x*1.24, 5.113, z*.651), .114, .026, GOLD, Z, 12)
            rivet(m, (x*1.24, 5.113, z*.665), Z*z, .05, NAVY)
            m.rod((x*1.24, 5.296, z*.24), (x*1.24, 5.20, z*.516), .022, INK)
    for s in SIDES:
        m.box((s*1.24, 5.176, 0), (.27, .19, 1.63), GOLD)
        m.box((s*1.025, 5.34, 0), (.142, .49, .64), NAVY)
        m.disk((s*1.107, 5.385, 0), .21, .056, SILVER, X)
        m.box((s*1.32, 5.39, 0), (.395, .377, .465), RED, .078)
        for i in range(5):
            m.box((s*1.32, 5.582, (i-2)*.066), (.238, .019, .032), INK, 0)
        for j in range(9):
            m.box(((j-4)*.213, 5.237, s*.85), (.126, .026, .154), CREAM, 0)
    m.box((0, 5.014, 0), (2.144, .088, 1.73), NAVY)
    m.box((0, 5.225, .808), (1.14, .41, .149), RED)
    m.text("OT  02", (0, 5.232, .884), .238, CREAM, .93)
    beacon(m, Vector((.84, 5.248, -.849)))
    return m


def trolley_axle():
    m = Model()
    for s in SIDES:
        p = Z*(s*RAIL)
        m.disk(p, .155, .164, INK, Z, 24)
        m.disk(p, .061, .46, SILVER, Z, 12)
        m.disk(p+Z*(s*.213), .098, .049, GOLD, Z, 16)
        for j in range(4):
            a = j*pi/2
            rivet(m, p+Z*(s*.238)+.064*(X*cos(a)+Y*sin(a)), s*Z, .017, INK)
    return m


def winch():
    m = Model()
    m.disk((0, 0, 0), .208, 1.846, INK, X)
    m.disk((0, 0, 0), .083, 2.024, STEEL, X)
    for s in SIDES:
        for x in (.061, .898):
            m.disk(X*(x*s), .297, .075, GOLD, X)
        for j in range(14):
            m.ring(X*(s*(.13+j*.054)), .222, .026, SILVER if j%4 else STEEL, X, 20)
    m.box((0, .204, 0), (.092, .025, .074), RED, 0)
    return m


def spreader():
    m = Model()
    m.box((0, .095, 0), (2.88, .137, .234), GOLD, .026)
    for i in range(-4, 5):
        stripe(m, (i*.271, .166, 0), .135, .201, .057, INK)
        stripe(m, (i*.271, .095, .119), .135, .113, -.04, INK, X, Y)
    for s in SIDES:
        m.box((s*1.24, .091, 0), (.206, .12, 1.468), OCHRE)
        for f in SIDES:
            m.box((s*1.43, .036, f*.706), (.204, .072, .142), INK)
            m.box((s*1.336, .091, f*.698), (.399, .102, .139), GOLD)
            m.disk((s*1.24, .165, f*.52), .093, .03, NAVY, count=12)
            m.bar((s*.76, .081, 0), (s*1.24, .081, f*.555), .065, GOLD)
            rivet(m, (s*1.43, .142, f*.7), Y, .033)
    m.disk((0, .19, 0), .141, .052, NAVY, count=16)
    arc(m, (0, .218, 0), X*.116, Y*.111, .029, SILVER)
    arc(m, (0, .411, 0), X*.115, Y*.128, .037, RED, pi*.5, pi*1.98)
    m.rod((0, .538, 0), (.109, .398, 0), .014, SILVER)
    return m


def container(index):
    m = Model()
    paint = (RED, BLUE, TEAL)[index]
    shade = (OCHRE, NAVY, NAVY)[index]
    # Flat wheel tracks and four casting tops share the y=1.12 datum.
    m.box((0, .547, 0), (2.86, 1.046, 1.444), shade, 0)
    for j in range(19):
        x = (j-9)*.149
        m.box((x, 1.078, 0), (.099, .04, 1.46), paint, .012)
    for f in SIDES:
        m.box((0, 1.109, f*.418), (3.12, .022, .224), paint, 0)
        m.box((0, 1.108, f*.622), (2.82, .018, .051), CREAM, 0)
        for h in (.063, 1.055):
            m.box((0, h, f*.749), (2.93, .105, .107), paint, .012)
        # Folded sheet with a recessed valley between trapezoidal ribs.
        for j in range(18):
            x = (j-8.5)*.155
            m.prism((x, .56, f*.748), [(-.073, -.035*f), (.073, -.035*f),
                    (.043, .033*f), (-.043, .033*f)], .927, paint, X, Z)
        for d in SIDES:
            x = d*1.445
            m.box((x, .56, f*.722), (.127, .933, .14), paint)
            for h in (.06, 1.06):
                m.box((d*1.44, h, f*.72), (.24, .12, .168), SILVER, .02)
                m.box((x, h, f*.804), (.104, .05, .012), INK, .005)
            m.box((d*1.44, 1.117, f*.72), (.109, .004, .065), INK, 0)
        m.box((0, .596, f*.79), (1.26, .415, .021), paint, .008)
        for x in (-1.072, -.893):
            stripe(m, (x, .56, f*.791), .109, .873, .154, CREAM, X, Y)
        for j in range(3):
            m.box((.887, .802-j*.074, f*.79), (.291-j*.041, .029, .012), CREAM, 0)
        # Gasketed doors, hinges, cam locks and folding handles.
        m.box((f*1.459, .561, 0), (.073, 1.078, 1.396), INK, 0)
        for d in SIDES:
            m.box((f*1.493, .558, d*.32), (.031, .943, .61), paint, .011)
            for h in (.17, .557, .946):
                m.box((f*1.512, h, d*.57), (.04, .062, .164), SILVER, 0)
            for z in (d*.128, d*.463):
                m.rod((f*1.532, .051, z), (f*1.532, 1.055, z), .019, SILVER, count=8)
                for h in (.117, .88):
                    m.box((f*1.527, h, z), (.063, .063, .076), STEEL, 0)
                m.box((f*1.543, .403, z+d*.06), (.029, .032, .155), GOLD, 0)
    m.text("OCEAN   0%d" % (index+1), (0, .6, .802), .216, CREAM, 1.12)
    m.box((0, 1.105, 0), (2.91, .014, .581), paint, 0)
    for i in range(index+1):
        m.box(((i-index*.5)*.274, 1.116, 0), (.143, .008, .478), CREAM, 0)
    for i in range(2):
        stripe(m, (-1.068+i*.202, 1.115, 0), .121, .575, .105, CREAM)
    return m


def bollard(m, x, z):
    p = Vector((x, 1.12, z))
    m.box(p+Y*.041, (.487, .082, .476), NAVY)
    for s in SIDES:
        for f in SIDES:
            rivet(m, p+X*(s*.186)+Z*(f*.18)+Y*.082, Y, .029)
    m.turn(p, [(.176, .082), (.126, .164), (.123, .35), (.188, .404)], INK, count=16)
    m.disk(p+Y*.434, .198, .067, GOLD, count=16)
    for j in range(3):
        m.ring(p+Y*(.187+j*.047), .145, .024, ROPE, count=14)


def docks():
    m = Model()
    # The low receiving apron sits entirely between the raised road piers.
    m.box((0, -.54, -5.15), (9.58, .98, 6.38), NAVY)
    for j in range(3):
        x = (j-1)*3.2
        m.box((x, -.026, -5.15), (3.176, .052, 6.36), DECK, 0)
        m.box((x, -.097, -1.971), (3.17, .142, .055), GOLD, 0)
        for f in SIDES:
            m.box((x+f*1.58, -.005, -2.95), (.018, .016, 1.806), CREAM, 0)
            m.box((x, -.005, -2.95+f*.89), (3.125, .016, .062), CREAM, 0)
        for i in range(5):
            stripe(m, (x+(i-2)*.57, .003, -4.12), .275, .204, .073, GOLD)
        # Isolated water cribs, with no lip above the seating plane.
        m.box((x, -.149, 0), (3.127, .226, 1.728), NAVY)
        m.box((x, -.018, 0), (3.117, .036, 1.68), STEEL, 0)
        for d in SIDES:
            for f in SIDES:
                p = Vector((x+d*1.28, 0, f*.677))
                m.rod(p-Y*1.21, p-Y*.248, .137, CEDAR)
                m.disk(p-Y*.31, .146, .065, INK, count=12)
                rivet(m, (x+d*1.308, -.149, f*.864), f*Z, .046)
        for j in range(6):
            stripe(m, (x+(j-2.5)*.478, -.148, .867), .21, .17, .053, GOLD, X, Y)
    for s in SIDES:
        x = 9.8*s
        m.box((x, .018, -.62), (10, 1.984, 14.66), NAVY, 0)
        # Paving and road top at 1.12. Inlaid rails leave the tyres clear.
        for f in SIDES:
            cuts = (4.8, 6.8, TRACK-.145, TRACK+.145, 10.8, 12.8, 14.8)
            for j, (lo, hi) in enumerate(zip(cuts, cuts[1:])):
                if j == 2:
                    continue
                mid = s*(lo+hi)/2
                for i in range(3):
                    m.box((mid, 1.065, f*(1.866+i*1.935)),
                          (hi-lo-.009, .11, 1.921), PAVER if (i+j)%3 else DECK, .007)
                m.box((mid, 1.065, f*.852), (hi-lo, .11, .09), CREAM, 0)
                m.box((mid, 1.065, f*.777), (hi-lo, .11, .06), GOLD, 0)
            for z in (1.38, 3.96, 5.97):
                bollard(m, s*5.226, f*z)
            for j in range(6):
                stripe(m, (s*(5.1+j*.473), 1.123, f*5.315), .226, .251, .072, GOLD)
            # Buffer blocks beyond the maximum bogie travel.
            m.box((s*TRACK, 1.252, f*4.99), (.5, .264, .236), OCHRE)
            m.box((s*TRACK, 1.31, f*4.848), (.423, .166, .081), INK)
        for start, end in [(4.8, TRACK-.145), (TRACK+.145, 14.8)]:
            m.box((s*(start+end)/2, 1.065, 0), (end-start, .11, 1.494), ROAD, 0)
        for d in SIDES:
            m.box((s*TRACK+d*.1125, 1.065, 0), (.065, .11, 13.416), INK, 0)
        m.box((s*TRACK, 1.065, 0), (.16, .11, 13.416), SILVER, 0)
        for j in range(10):
            m.box((s*(5.234+j), 1.122, 0), (.483, .004, .05), CREAM, 0)
        for j in range(9):
            z = (j-4)*1.478
            if abs(z) > 1.02:
                m.box((s*4.747, .298, z), (.135, 1.468, .351), RUBBER)
                for h in (.644, .858):
                    m.box((s*4.737, h, z), (.154, .089, .36), GOLD, 0)
            m.box((s*(5.32+j*1.08), .295, 6.73), (.275, 1.55, .32), CEDAR)
            m.box((s*(5.32+j*1.08), .85, 6.73), (.286, .102, .347), STEEL)
        for j in range(17):
            z = (j-8)*.594
            if abs(z) > .93:
                for d in SIDES:
                    m.box((s*TRACK+d*.216, 1.126, z), (.142, .012, .127), NAVY, 0)
                    rivet(m, (s*TRACK+d*.226, 1.132, z), Y, .037)
        # Timber export crates, lashing bands and coiled hawser outside
        # the crane's travel. Keep the truck's approaches uncluttered.
        for j in range(3):
            p = Vector((s*(9.86+1.225*j), 1.12, -3.597))
            h = (.89, 1.176, .76)[j]
            m.box(p+Y*(h/2), (1.151, h, 1.622), CEDAR)
            for k in range(6):
                m.box(p+Y*(h+.012)+Z*((k-2.5)*.266), (1.14, .024, .249), WOOD, 0)
            for d in SIDES:
                m.box(p+X*(d*.427)+Y*(h/2+.02), (.085, h+.04, 1.644), NAVY, 0)
                m.box(p+Y*(h/2)+X*(d*.534)+Z*.818, (.08, h, .046), WOOD, 0)
                m.box(p+Y*(h/2+d*(h/2-.06))+Z*.819, (1.039, .1, .051), WOOD, 0)
            m.bar(p+Vector((-.48, .088, .842)), p+Vector((.48, h-.088, .842)), .087, WOOD, .05)
            m.box(p+Vector((.134, h+.028, .318)), (.32, .008, .267), CREAM, 0)
            for k in range(3):
                m.box(p+Vector((.134, h+.034, .265+k*.052)), (.22, .004, .021), INK, 0)
        p = Vector((s*6.29, 1.162, 4.143))
        for j in range(4):
            m.ring(p, .206+j*.083, .041, ROPE, count=24)
        for z in (2.41, -2.5):
            p = Vector((s*5.26, 1.19, z))
            m.ring(p, .298, .069, RED, count=24)
            for j in range(4):
                arc(m, p, X*.298, Z*.298, .074, CREAM, j*pi/2-.152, j*pi/2+.152, 4)
    return m


def truck():
    m = Model()
    # Cab-over packet van, split windscreen, sun visor and varnished dropsides.
    m.box((0, .343, 0), (2.314, .136, .657), INK, .038)
    m.box((.67, .663, 0), (.912, .431, 1.012), RED, .105)
    m.box((.635, 1.035, 0), (.791, .398, .971), GLASS, .105)
    m.box((.654, .855, 0), (.884, .079, 1.014), CREAM, .108)
    m.box((.64, 1.241, 0), (.948, .094, 1.074), CREAM, .113)
    m.box((.608, 1.283, 0), (.739, .062, .906), GOLD, .137)
    m.box((1.036, 1.047, 0), (.036, .335, .036), CREAM)
    m.box((1.087, 1.219, 0), (.184, .032, .873), RED)
    m.box((1.129, .595, 0), (.049, .322, .514), INK, .021)
    for j in range(5):
        m.box((1.16, .471+j*.06, 0), (.024, .023, .488), SILVER, .006)
    m.box((-.439, .482, 0), (1.327, .077, 1.022), RED)
    m.box((-.443, .539, 0), (1.278, .041, 1.016), WOOD, .017)
    for s in SIDES:
        m.box((s*1.15, .353, 0), (.128, .115, 1.039), SILVER)
        m.box((s*1.223, .355, 0), (.026, .104, .326), GOLD, .008)
        m.disk((1.112, .643, s*.367), .099, .082, SILVER, X, 16)
        m.disk((1.16, .643, s*.367), .076, .035, LIGHT, X, 16)
        m.box((-1.111, .459, s*.404), (.046, .089, .139), LENS)
        for x in (.291, .915):
            m.box((x, 1.052, .48*s), (.055, .348, .035), CREAM)
        m.box((.474, .761, s*.51), (.127, .032, .023), SILVER)
        m.rod((.936, .92, .428*s), (.941, 1.01, .59*s), .015, NAVY)
        m.box((.941, 1.049, .584*s), (.058, .132, .091), CREAM)
        for j in range(2):
            m.box((-.454, .634+j*.136, .493*s), (1.335, .118, .051), WOOD, .009)
            m.box((-1.098, .634+j*.136, 0), (.049, .118, .974), CEDAR, .008)
        for x in (-1.044, -.465, .132):
            m.box((x, .666, s*.521), (.076, .34, .04), TEAL, .009)
            for y in (.62, .772):
                rivet(m, (x, y, .541*s), s*Z, .016)
        for x in (-.733, .733):
            arc(m, (x, .218, .526*s), .255*X, .255*Y, .027, RED, 0, pi, 12)
    for x, h, dye in [(-.765, .426, TEAL), (-.19, .541, NAVY)]:
        m.box((x, .56+h/2, 0), (.514, h, .819), dye, .035)
        m.box((x, .56+h/2, 0), (.085, h+.013, .833), CREAM, .012)
        m.box((x, .56+h/2, 0), (.526, h+.015, .073), CREAM, .012)
        m.box((x+.127, .57+h, -.198), (.128, .008, .177), GOLD, 0)
    return m


def truck_axle():
    m = Model()
    m.disk((0, 0, 0), .053, .86, INK, Z, 12)
    for side in SIDES:
        p = Z*(side*.42)
        m.disk(p, .218, .158, RUBBER, Z, 32)
        m.disk(p+side*Z*.078, .151, .025, CREAM, Z, 24)
        m.disk(p+side*Z*.092, .102, .027, RED, Z, 18)
        m.disk(p+side*Z*.111, .05, .023, SILVER, Z, 12)
        for j in range(6):
            a = j*tau/6
            rivet(m, p+Z*(side*.106)+.079*(X*cos(a)+Y*sin(a)), Z*side, .014)
    return m


def assembly():
    def piece(name, model, at=(0, 0, 0), parent=None):
        obj = model.build(name)
        obj.parent = parent
        obj.location = point(at)
        return obj

    piece("BasinAndRails", docks())
    crane = piece("TravellingGantry", bridge(), (0, 0, -2.95))
    trolley = piece("Trolley", carriage(), (3.2, 0, 0), crane)
    piece("WinchDrum", winch(), (0, 5.385, 0), trolley)
    piece("Spreader", spreader(), (3.2, 2.87, -2.95))
    for i, (x, z) in enumerate(LEADS):
        m = Model()
        m.rod((0, 0, -.5), (0, 0, .5), .022, INK)
        cable = piece(f"Cable{i}", m, (3.2+x, 3.975, -2.95+z))
        cable.rotation_euler.x = -pi/2
        cable.scale.y = 1.85
    van = piece("HarbourVan", truck(), (-10.07, 1.12, 0))
    for i, s in enumerate(SIDES):
        piece(f"Bogie{i}", bogie(), (0, 1.33, s*1.14), crane)
        piece(f"TrolleyAxle{i}", trolley_axle(), (s*1.026, 5.055, 0), trolley)
        piece(f"VanAxle{i}", truck_axle(), (s*.733, .218, 0), van)
    for i, x in enumerate(RACK):
        piece(f"Container{i}", container(i), (x, 1.75 if i == 0 else 0, -2.95))


def export():
    OUT.parent.mkdir(exist_ok=True, parents=True)
    expected = {obj.name for obj in bpy.context.scene.objects}
    result = bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB",
            export_texcoords=False, export_normals=True, export_cameras=False,
            export_lights=False, export_apply=False, export_animations=False)
    data = OUT.read_bytes()
    magic, version, length, size, kind = struct.unpack_from("<4sIIII", data)
    assert result == {"FINISHED"} and (magic, version, length, kind) == (b"glTF", 2, len(data), 0x4E4F534A)
    doc = json.loads(data[20:20+size])
    nodes = {node["name"]: node for node in doc["nodes"] if "mesh" in node}
    assert nodes.keys() == expected and len(nodes) == 19
    assert not any("uri" in b for b in doc["buffers"])
    for name, node in nodes.items():
        parts = doc["meshes"][node["mesh"]]["primitives"]
        coords = [doc["accessors"][p["attributes"]["POSITION"]] for p in parts]
        lo = [round(min(c["min"][i] for c in coords), 5) for i in range(3)]
        hi = [round(max(c["max"][i] for c in coords), 5) for i in range(3)]
        print(name, lo, hi)
        if name.startswith("Container"):
            assert lo == [-1.56, 0, -.81] and hi == [1.56, 1.12, .81]
        if name.startswith("Cable"):
            assert lo[2] == -.5 and hi[2] == .5
    tris = sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"])
    print(f"Verified {OUT.name}: {length:,} bytes, {tris:,} triangles, {len(nodes)} nodes")


def proof():
    # Inspect the exported hierarchy, not just the source geometry.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    bpy.ops.import_scene.gltf(filepath=str(OUT))
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 5
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1400, 800
    scene.render.resolution_percentage = 100
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.55, .72, .86, 1)
    bpy.ops.object.light_add(type="SUN", location=(0, 0, 12))
    sun = bpy.context.object
    sun.rotation_euler = (.5, -.48, -.32)
    sun.data.energy, sun.data.angle = 2.4, .16
    bpy.ops.mesh.primitive_plane_add(size=130, location=(0, 0, -.43))
    bpy.context.object.data.materials.append(finish("Water", "1698AE", .13, .3))
    bpy.ops.object.camera_add(location=point((0, 15, 14.5)))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (point((0, 1.9, -.38))-cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 25.55
    scene.render.filepath = str(Path(tempfile.gettempdir()) / "ocean_freight_proof.png")
    bpy.ops.render.render(write_still=True)
    for i in range(3):
        scene.objects[f"Container{i}"].location = point(((i-1)*3.2, 0, 0))
    scene.objects["HarbourVan"].location = point((.47, 1.12, 0))
    scene.objects["Spreader"].location = point((3.2, 3.4, -2.95))
    for i, (x, z) in enumerate(LEADS):
        cable = scene.objects[f"Cable{i}"]
        cable.location = point((3.2+x, 4.24, -2.95+z))
        cable.scale.y = 1.32
    cam.location = point((10.5, 8.9, 15))
    cam.rotation_euler = (point((0, 1.69, -.12))-cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = 16
    scene.render.filepath = str(Path(tempfile.gettempdir()) / "ocean_freight_crossing.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    assert bpy.app.version[:2] == (5, 3)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    assembly()
    export()
    if "--proof" in sys.argv:
        proof()
