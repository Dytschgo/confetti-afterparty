"""Blender 5.3 -b -t 4 -P scripts/blender/minigame_express_summit.py [-- --render]

Summit Run library. Model in stage metres, Y up, -Z forward. All actuators
export at their actual pivots. Only the optional proof renders use temp files.
"""
import sys
from pathlib import Path
from math import cos, sin, pi, tau
import tempfile

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))
import prop_mesh as pm

OUTPUT = Path(__file__).resolve().parents[2] / "assets/props/minigames/express_summit.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
SIDES = (-1, 1)
parts = []
kit = {}


def finish(name, rgb, metal=0.0, rough=.49, glow=0):
    return pm.material(name, rgb, metal, rough, glow)


jade = finish("Malachite enamel", "137576", .46, .24)
teal = finish("Midnight lacquer", "073846", .36, .25)
ink = finish("Blued iron", "121f33", .48, .38)
steel = finish("Machined nickel", "9ab9cc", .74, .24)
gold = finish("Champagne brass", "ffcf71", .71, .24)
bronze = finish("Antique bronze", "ad6232", .56, .34)
red = finish("Vermilion", "b72437", .34, .32)
wood = finish("Oiled walnut", "702d21", .12, .33)
cream = finish("Porcelain", "ffe5ae", .03, .36, .42)
light = finish("Tungsten", "ffca68", .02, .3, 3.4)
fire = finish("Hot coals", "ff531b", .03, .38, 3.1)
mint = finish("Polar lights", "4dffd2", .06, .32, 1.65)
rock = finish("Gneiss", "4c6285", .04, .76)
slate = finish("Basalt", "293959", .04, .8)
snow = finish("Alpine powder", "e1f5ff", .02, .75)
ice = finish("Glacier", "69ceff", .13, .26, .32)
fir = finish("Silver fir", "0d5457", .04, .71)


def box(p, dims, mat, bevel=0):
    parts.append(pm.box("block", p, dims, mat, bevel))


def bar(a, b, width, depth, mat):
    direction = Vector(b) - Vector(a)
    parts.append(pm.box("rib", (Vector(a)+Vector(b))/2, (width, direction.length, depth),
                        mat, 0 if width < .019 or width > .085 else width*.11, direction))


def cyl(p, axis, radius, length, mat, n=20):
    parts.append(pm.cylinder("boss", p, axis, radius, length, mat, n, False))


def ring(p, axis, radius, wire, mat, n=32):
    parts.append(pm.tube_ring("bead", p, axis, radius, wire, mat, n))


def turn(p, axis, profile, mat, n=32):
    parts.append(pm.lathe("revolve", p, axis, profile, mat, n))


def batch(name, origin=(0, 0, 0)):
    obj = pm.merge(name, parts, origin)
    kit[name] = obj
    parts.clear()


def rivets(center, radius, count, mat, size=.015):
    x, y, z = center
    for i in range(count):
        a = i * tau / count
        cyl((x + radius*cos(a), y + radius*sin(a), z), Z, size, size, mat, 6)


def running_gear():
    # Fixed axle frame, independent of the sprung boiler. The wheel tread
    # radius, rod journal throw and axle stations are shared with the stage.
    box((0, .53, 0), (1.13, .33, 3.17), ink, .05)
    box((0, .772, 0), (1.071, .236, 3.107), ink, .028)
    for z in (-.95, 0, .95):
        cyl((0, .37, z), X, .085, 1.53, steel)
    for side in SIDES:
        cyl((side*.73, .44, -1.506), Z, .18, .306, teal)
        for z in (-1.619, -1.39):
            cyl((side*.73, .44, z), Z, .19, .047, gold)
        box((side*.72, .775, 0), (.48, .052, 3.28), ink, .014)
        box((side*.961, .776, 0), (.022, .052, 3.22), gold)
    batch("AxleFrame")
    for side, suffix in [(-1, "L"), (1, "R")]:
        for index, z in enumerate((-.95, 0, .95)):
            x, y = side*.72, .37
            p = (x, y, z)
            turn(p, X, [(.30, -.063), (.36, -.063), (.37, -.05),
                        (.37, .05), (.36, .063), (.30, .063)], steel, 48)
            ring((x+side*.062, y, z), X, .308, .023, red)
            ring((x+side*.066, y, z), X, .343, .008, gold)
            for k in range(6):
                a = pi*k/6
                dy, dz = .314*cos(a), .314*sin(a)
                bar((x, y-dy, z-dz), (x, y+dy, z+dz), .055, .045, red)
            cyl(p, X, .105, .146, bronze)
            cyl((x+side*.081, y, z), X, .073, .022, gold)
            cyl((x+side*.10, y, z+.195), X, .048, .116, bronze)
            batch(f"DriveWheel{suffix}{index}", p)
        x = side*.855
        box((x, .37, .195), (.047, .085, 1.90), steel, .012)
        box((x+side*.024, .37, .195), (.007, .027, 1.89), ink)
        for z in (-.95, 0, .95):
            cyl((x, .37, z+.195), X, .08, .062, gold)
            cyl((x+side*.04, .37, z+.195), X, .045, .024, ink, 8)
            cyl((x+side*.055, .37, z+.195), X, .026, .012, steel, 6)
        batch("CouplingRod"+suffix, (x, .37, .195))


def locomotive():
    box((0, .869, 0), (1.86, .078, 3.32), jade, .022)
    for side in SIDES:
        box((side*.93, .866, 0), (.023, .04, 3.3), bronze)
    # Boiler lagging, fluted stack, regulator dome and steam lines.
    cyl((0, 1.158, -.649), Z, .489, 1.94, jade, 56)
    for z in (-1.59, -1.49, -.96, -.43, .10):
        cyl((0, 1.158, z), Z, .503, .04, gold, 48)
        ring((0, 1.158, z+.027), Z, .491, .01, bronze)
    for side in SIDES:
        for j in range(3):
            box((side*.49, 1.14-j*.055, -.65), (.021, .021, 1.81-j*.15), gold)
        cyl((side*.51, 1.36, -.66), Z, .027, 1.8, bronze)
        for z in (-1.44, -.73, .14):
            cyl((side*.46, 1.36, z), X, .036, .132, gold, 10)
    turn((0, 1.59, -1.268), Y,
         [(.096, 0), (.18, 0), (.176, .071), (.124, .106),
          (.166, .222), (.175, .258), (.107, .258)], ink)
    for y, r in ((1.66, .173), (1.838, .176)):
        ring((0, y, -1.268), Y, r, .015, gold)
    cyl((0, 1.72, -1.268), Y, .108, .024, ink)
    cyl((0, 1.642, -.616), Y, .127, .111, bronze)
    cyl((0, 1.69, -.616), Y, .142, .041, gold)
    batch("BrassBoiler")
    # Hinged smokebox door with winged north star.
    cyl((0, 1.158, -1.635), Z, .484, .075, ink, 48)
    ring((0, 1.158, -1.677), Z, .448, .034, gold, 48)
    ring((0, 1.158, -1.674), Z, .356, .011, bronze)
    rivets((0, 1.158, -1.681), .393, 24, steel)
    for i in range(3):
        box((0, 1.217-i*.059, -1.691), (.64-i*.118, .032, .028), gold, .008)
    cyl((0, 1.158, -1.712), Z, .151, .036, bronze)
    cyl((0, 1.158, -1.733), Z, .129, .023, teal)
    for i in range(4):
        a = pi*i/4
        r = .115 if i%2 == 0 else .077
        bar((-r*cos(a), 1.158-r*sin(a), -1.756),
            (r*cos(a), 1.158+r*sin(a), -1.756), .018, .015, light)
    batch("NorthStarNose")
    for side in SIDES:
        x = .708*side
        box((x, .968, -1.518), (.16, .179, .184), bronze, .018)
        cyl((x, 1.113, -1.514), Z, .168, .296, teal, 32)
        for z in (-1.645, -1.405):
            ring((x, 1.113, z), Z, .165, .022, gold)
        cyl((x, 1.113, -1.677), Z, .143, .053, gold, 32)
        cyl((x, 1.113, -1.709), Z, .121, .026, light, 32)
        ring((x, 1.113, -1.725), Z, .089, .006, cream)
        batch("Headlamp"+("L" if side < 0 else "R"))
    box((0, .714, -1.71), (1.91, .193, .142), red, .029)
    for side in SIDES:
        for y, z, mat in [(.139, -2.129, steel), (.593, -1.858, gold)]:
            bar((0, y, z), (side*.967, y, z+.228), .066, .074, mat)
        for i in range(1, 9):
            x = side*.113*i
            bar((x, .144, -2.128+i*.027), (x, .612, -1.858+i*.027), .074, .064, red)
        for i in range(4):
            cyl((side*(.18+i*.214), .714, -1.788), Z, .029, .02, gold, 8)
    bar((0, .137, -2.13), (0, .631, -1.836), .11, .09, gold)
    batch("Snowplow")
    # Open observation cab. Keep front aperture clear for the driver's view.
    for side in SIDES:
        for z in (.344, 1.52):
            box((side*.877, 1.845, z), (.111, 1.935, .119), teal, .02)
            box((side*.877, 1.987, z+.06), (.042, 1.516, .015), gold)
            for y in (1.481, 2.644):
                box((side*.877, y, z), (.14, .084, .148), gold, .012)
        box((side*.875, 1.148, .933), (.109, .53, 1.296), teal, .028)
        box((side*.934, 1.153, .926), (.016, .364, 1.064), jade, .008)
        for y in (1.0, 1.306, 1.427):
            box((side*.933, y, .93), (.039, .028, 1.231), gold)
    # Raised gilded luggage tray over right footplate.
    for x in (.493, .845):
        box((x, 1.191, -.132), (.044, .598, .431), bronze)
    box((.669, 1.49, -.132), (.493, .051, .615), gold, .019)
    for x in (.443, .894):
        box((x, 1.544, -.132), (.029, .088, .609), bronze, .01)
    box((0, 2.78, .93), (2.015, .154, 1.602), teal, .068)
    box((0, 2.825, .93), (2.028, .046, 1.626), gold, .019)
    box((0, 2.893, .93), (1.94, .114, 1.523), jade, .055)
    box((0, 2.99, .93), (1.319, .11, 1.18), teal, .038)
    for i in range(9):
        box(((i-4)*.135, 2.99, 1.525), (.094, .063, .02), light)
    batch("ObservationCab")

def controls():
    box((.648, 1.193, .567), (.153, .141, .275), bronze, .021)
    box((0, 1.258, .307), (1.676, .791, .251), teal, .062)
    box((0, 1.61, .32), (1.658, .084, .263), gold, .024)
    box((0, 1.479, .444), (1.566, .298, .054), wood, .027)
    for x in (-.194, .194):
        cyl((x, 1.568, .478), Z, .174, .08, bronze, 40)
        cyl((x, 1.568, .523), Z, .145, .018, cream, 40)
        ring((x, 1.568, .528), Z, .156, .016, gold, 40)
        for i in range(25):
            a = (i-12)*pi/16
            r = .099 if i%4 == 0 else .116
            bar((x+sin(a)*r, 1.568+cos(a)*r, .535),
                (x+sin(a)*.134, 1.568+cos(a)*.134, .535),
                .009 if i%4 == 0 else .005, .005, red if i > 20 else ink)
        for k in range(3):
            box((x, 1.505+.01*k, .535), (.045-.008*k, .005, .003), bronze)
    box((.569, 1.532, .478), (.377, .161, .03), gold, .012)
    box((.569, 1.532, .496), (.356, .144, .016), ink, .008)
    cyl((0, 1.383, .476), Z, .05, .058, gold)
    cyl((-.568, 1.459, .556), Z, .053, .211, bronze)
    batch("PressureGauges")
    for x, name in [(-.194, "PressureNeedle"), (.194, "SpeedNeedle")]:
        p = (x, 1.568, .548)
        box((x, 1.611, .548), (.011, .158, .008), red, .003)
        cyl(p, Z, .021, .027, ink)
        cyl((x, 1.568, .565), Z, .011, .012, gold)
        batch(name, p)
    p = (-.568, 1.459, .686)
    ring(p, Z, .202, .023, wood, 44)
    ring((p[0], p[1], .705), Z, .202, .006, gold, 44)
    for k in range(4):
        a = k*pi/2
        bar(p, (p[0]+.197*sin(a), p[1]+.197*cos(a), .686), .029, .018, gold)
    cyl(p, Z, .061, .068, gold)
    cyl((p[0], p[1], .726), Z, .044, .021, teal)
    batch("Handwheel", p)
    p = (.648, 1.234, .658)
    cyl(p, X, .06, .128, bronze)
    cyl((.648, 1.404, .658), Y, .022, .346, gold)
    cyl((.648, 1.573, .658), X, .043, .162, red)
    for x in (.557, .739):
        cyl((x, 1.573, .658), X, .046, .026, gold)
    batch("BrakeLever", p)
    box((0, 1.126, .46), (.769, .371, .08), ink, .039)
    box((0, 1.126, .501), (.65, .31, .056), bronze, .027)
    box((0, 1.126, .532), (.571, .243, .025), fire, .012)
    for i in range(-5, 6):
        box((i*.05, 1.09, .546), (.029, .096+.047*cos(i*4), .01), light)
        box((i*.05, 1.126, .557), (.017, .255, .019), ink)
    for x in (-.35, .35):
        for y in (1.029, 1.223):
            cyl((x, y, .512), Z, .019, .033, gold, 8)
    batch("Firebox")


def bridge():
    # Flush street-running tracks. Split the upper surface at each rail so
    # nickel, stone and inset sleepers never compete for the same pixels.
    box((0, -.341, 0), (13.12, .48, 2), slate)
    for lane in (-3.36, 0, 3.36):
        for side in SIDES:
            x = lane+.72*side
            box((x, -.051, 0), (.14, .102, 2), steel)
            for edge in SIDES:
                box((x+.09*edge, -.051, 0), (.04, .102, 2), ink)
        for i in range(3):
            z = (i-1)*2/3
            for x, width in [(lane, 1.22), (lane-1.255, .85), (lane+1.255, .85)]:
                if x == lane:
                    box((x, -.051, z), (.952, .102, .184), teal)
                    for side in SIDES:
                        box((x+.523*side, -.051, z), (.094, .102, .184), bronze)
                        box((x+.59*side, -.051, z), (.04, .102, .184), teal)
                else:
                    box((x, -.051, z), (width, .102, .184), teal)
                box((x, -.051, z+.212667), (width, .102, .241333), slate)
                box((x, -.051, z-.212667), (width, .102, .241333), slate)

    for side in SIDES:
        box((side*5.8, -.051, 0), (1.52, .102, 2), rock)
        for j in range(2):
            box((side*6.294, .218, j-.5), (.508, .438, .985), rock if j else slate, .012)
        box((side*6.294, .466, 0), (.576, .097, 2), snow)
        box((side*6.294, .59, 0), (.137, .157, .132), bronze)
        box((side*6.294, .816, 0), (.078, .531, .085), gold)
        for y in (.682, 1.071):
            box((side*6.294, y, 0), (.101, .075, 2), gold)
        box((side*6.55, -.233, 0), (.11, .078, 2), bronze)
    batch("ViaductRails")
    # Ashlar piers and segmented voussoirs span eight metres per module.
    for side in SIDES:
        box((side*5.77, -5.654, -4), (1.185, 10.24, 1.152), slate)
        box((side*5.77, -3.867, -4), (1.449, .306, 1.463), rock)
        box((side*5.77, -4.13, -4), (1.297, .22, 1.29), bronze)
        for i in range(13):
            verts = []
            for x in (side*5.18, side*6.353):
                for a in (i*pi/13, (i+1)*pi/13):
                    y, z = -3.91+2.716*sin(a), 3.48*cos(a)
                    verts += [(x, y, z), (x, -.561, z)]
            faces = [(0,1,3,2), (6,7,5,4), (0,2,6,4), (1,5,7,3), (0,4,5,1), (2,3,7,6)]
            if side < 0:
                faces = [f[::-1] for f in faces]
            parts.append(pm.mesh("Voussoir", verts, faces, rock if i%2 else slate))
    batch("StoneVault")
    cyl((0, 1.389, 0), Y, .09, 1.794, bronze, 10)
    for y, r in ((1.182, .158), (1.864, .187), (2.39, .214), (2.464, .137)):
        cyl((0, y, 0), Y, r, .069, gold, 10)
    cyl((0, 2.137, 0), Y, .16, .496, light, 10)
    for x in (-.127, .127):
        for z in (-.105, .105):
            box((x, 2.137, z), (.021, .506, .023), teal)
    batch("PlatformLantern")


def gate():
    # A full-width speed gate. No uprights inside the steering envelope.
    for side in SIDES:
        x = 6.325*side
        box((x, 3.025, 0), (.56, 3.83, .64), teal, .05)
        for y, w in ((1.197, .786), (1.4, .67), (4.26, .683), (4.81, .795)):
            box((x, y, 0), (w, .178, w), gold, .025)
        for k in (-1, 0, 1):
            box((x+k*.157, 2.823, .328), (.064, 2.561-.42*abs(k), .054), gold, .017)
        for i in range(4):
            box((x-side*(.16+i*.146), 4.86+i*.154, 0), (.857, .244, .536), bronze, .032)
    for i in range(24):
        a, b = i*pi/24, (i+1)*pi/24
        for y, w, mat in [(4.94, .421, teal), (4.687, .088, gold), (5.178, .135, gold)]:
            bar((6.315*cos(a), y+1.486*sin(a), 0),
                (6.315*cos(b), y+1.486*sin(b), 0), w, w, mat)
    for side in SIDES:
        for k in range(3):
            bar((side*.48, 6.015+.192*k, .294),
                (side*(1.21+.298*k), 6.116+.192*k, .294), .114, .092, gold)
    cyl((0, 6.348, .258), Z, .735, .263, gold, 40)
    cyl((0, 6.348, .402), Z, .649, .097, teal, 40)
    rivets((0, 6.348, .46), .577, 16, gold, .029)
    batch("BrassSpeedGate")
    for side in SIDES:
        for y in (6.161, 6.438):
            bar((side*.305, y-.071, .475), (0, y+.156, .475), .091, .087, mint)
        for i in range(12):
            a, b = (i+.06)*pi/24, (i+.94)*pi/24
            bar((side*6.315*cos(a), 4.94+1.486*sin(a), .224),
                (side*6.315*cos(b), 4.94+1.486*sin(b), .224), .123, .054, mint)
        for i in range(3):
            for d in SIDES:
                bar((side*6.325+d*.202, 1.81+i*.706, .394),
                    (side*6.325, 2.018+i*.706, .394), .074, .075, mint)
    batch("GateLights")

def crag(p, size, mat, seed=0, n=9):
    # Irregular faceted silhouette with a flat foot, never below the deck.
    x, y, z = p
    rx, h, rz = size
    verts = []
    for j, (height, r) in enumerate(((0, .79), (.32, .97), (.78, .73), (1, .28))):
        for k in range(n):
            a = tau*k/n + seed + j*.124
            w = r*(.95+.05*sin(k*7.25+seed))
            verts.append((x+rx*w*cos(a), y+h*height*(.94+.06*sin(k*2.4+seed)), z+rz*w*sin(a)))
    faces = [tuple(range(n)), tuple(reversed(range(n*3, n*4)))]
    for j in range(3):
        for k in range(n):
            a, b = j*n+k, j*n+(k+1)%n
            faces.extend([(a, a+n, b+n), (a, b+n, b)])
    parts.append(pm.mesh("Schist", verts, faces, mat))


def hazards():
    crag((0, 0, 0), (1.02, .273, .92), snow, .3, 14)
    for i in range(13):
        a = i*tau/13
        p = (.776*cos(a), .082, .663*sin(a))
        crag(p, (.194, .156+.065*sin(i*3), .18), snow if i%3 else ice, i, 6)
        x, y, z = .6*cos(a), .272+.03*cos(5*a), .553*sin(a)
        bar((x, y, z), (x+.084*cos(4*a), y+.023, z+.085*sin(4*a)),
            .058, .028, (red, gold, mint)[i%3])
    batch("ConfettiDrift")
    cyl((0, .306, 0), Y, .097, .601, wood, 9)
    for j in range(4):
        radius, base = .621-.103*j, .246+.302*j
        for dy, r, mat in [(0, radius, fir), (.083, radius*.889, snow)]:
            verts = []
            for i in range(18):
                a = i*tau/18+j
                w = r*(1-.218*(i%2))
                verts.append((w*cos(a), base+dy+.073*(i%2)+.022*sin(3*a), w*sin(a)))
            verts.append((0, base+dy+.617, 0))
            faces = [(i, 18, (i+1)%18) for i in range(18)] + [tuple(range(18))]
            parts.append(pm.mesh("Boughs", verts, faces, mat))
    batch("SnowPine")
    for i, (x, z, r) in enumerate([(-.137, -.083, .634), (.372, .225, .356), (-.35, .377, .247)]):
        crag((x, .071, z), (r, r*1.464, r*.836), rock, i)
        crag((x, .071+r*1.004, z), (r*.835, .52*r, r*.714), snow, i)
    batch("SnowBoulder")
    crag((0, 0, 0), (.673, .71, .616), ice)
    crag((0, .464, 0), (.593, .344, .536), snow)
    batch("AvalancheBlock")
    for i in range(5):
        x = (i-2)*.156
        h = .279+.149*cos(i*3)
        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=.006, radius2=.104,
                                        depth=h, location=pm.point((x, .512-h*.5, .49-.032*abs(i-2))))
        tip = bpy.context.object
        tip.data.materials.append(ice if i%2 else snow)
        parts.append(tip)
    batch("FallingIcicles")


def proof():
    # Reuse the exported pivots in a short length of track for inspection.
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 7
    scene.cycles.use_denoising = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x, scene.render.resolution_y = 1200, 675
    scene.world = bpy.data.worlds.new("Dusk")
    scene.world.color = (.108, .172, .292)
    scene.view_settings.view_transform = "AgX"
    for name, position, power, rgb, size in [
        ("Key", (4, 7, -4), 1140, (1, .81, .56), 5),
        ("Rim", (-4, 4, 1), 820, (.35, .81, 1), 4),
        ("Cab", (0, 2.56, 1.375), 22, (1, .79, .56), 1.2),
        ("Gate", (2, 7, -9), 1440, (.63, .8, 1), 6)
    ]:
        data = bpy.data.lights.new(name, "AREA")
        data.energy, data.color, data.size = power, rgb, size
        obj = bpy.data.objects.new(name, data)
        scene.collection.objects.link(obj)
        obj.location = pm.point(position)
        obj.rotation_euler = (pm.point((0, 1, 0 if name != "Gate" else -14))-obj.location).to_track_quat("-Z","Y").to_euler()
    for i in range(-4, 13):
        if i:
            obj = kit["ViaductRails"].copy()
            scene.collection.objects.link(obj)
            obj.location = pm.point((0, 0, -2*i))
    for name in ("BrassSpeedGate", "GateLights"):
        kit[name].location = pm.point((0, 0, -15))
    kit["PlatformLantern"].location = pm.point((6.294, 0, -7))
    for i, names in enumerate([["SnowPine"], ["SnowBoulder"], ["AvalancheBlock", "FallingIcicles"]]):
        for name in names+["ConfettiDrift"]:
            obj = kit[name]
            if name == "ConfettiDrift" and i > 0:
                obj = obj.copy()
                scene.collection.objects.link(obj)
            obj.location = pm.point(((i-1)*3.65, .19 if name != "ConfettiDrift" else 0, -12-2*(i%2)))
            obj.scale = (1.7, 1.7, 1.7)
    for name, color, p, size in [
        ("Proof luggage", red, (.669, 1.674, -.148), (.36, .296, .406)),
        ("Proof tray belt", bronze, (.574, 1.674, -.148), (.026, .31, .418)),
        ("Proof tray belt", bronze, (.764, 1.674, -.148), (.026, .31, .418)),
    ]:
        pm.box(name, p, size, color, .01)
    for i in range(6):
        h = .028+i*.016
        pm.box("Proof meter", (.431+i*.055, 1.477+h/2, .509),
               (.038, h, .012), mint if i<4 else ink, 0)
    kit["PressureNeedle"].rotation_euler.y = .6
    kit["SpeedNeedle"].rotation_euler.y = -.8
    bpy.ops.object.camera_add()
    camera = scene.camera = bpy.context.object
    for suffix, pos, target, lens in [
        ("exterior", (5.6, 3.3, -7.05), (0, 1.27, 0), 45),
        ("driver", (0, 2.17, 1.63), (0, -.45, -11.37), 17.19),
    ]:
        camera.location = pm.point(pos)
        camera.rotation_euler = (pm.point(target)-camera.location).to_track_quat("-Z", "Y").to_euler()
        camera.data.lens = lens
        scene.render.filepath = str(Path(tempfile.gettempdir()) / f"express_summit_{suffix}.png")
        bpy.ops.render.render(write_still=True)


running_gear()
locomotive()
controls()
bridge()
gate()
hazards()
OUTPUT.parent.mkdir(exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", export_yup=True,
                          export_animations=False, export_texcoords=False)
print(f"Exported {len(kit)} parts to {OUTPUT}")
if "--" in sys.argv and "--render" in sys.argv[sys.argv.index("--")+1:]:
    proof()
