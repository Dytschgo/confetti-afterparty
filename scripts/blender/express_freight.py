"""Confetti wagon and platform signal of the Midnight Express deliveries.

Run with Blender --background --factory-startup --python this_file.py, with an
optional "-- --render <png>" for a check picture. Authored in Godot metres (+Y up).
The wagon opens on +Z. Its doors, chute and load are separate objects, so the
hall can slide, drop and empty them. Same finishes as the Pullman set.
"""
import random
import sys
from math import cos, pi, sin, tau
from pathlib import Path

import bpy

RENDER = sys.argv[sys.argv.index("--render")+1] if "--render" in sys.argv else ""
sys.argv = [sys.argv[0], "--", "none"]  # The kit builds its own props unless told otherwise.
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import hero_express_neon as kit
from hero_express_neon import (V, X, Y, Z, Matrix, box, disk, pipe, plate, ring, rod, roof, rounded,
    surface, turned, brass, gold, ink, wine, teal, wood, light, bulb)

OUT = kit.OUT
SIDES = (-1, 1)
HALF = 2.44
DOOR = 1.16
FLOOR = 1.12
HEAD = 3.18
SKIN = 1.19
paper = [kit.material(n, c, .0, .8) for n, c in [("Paper cream", "ffdc88"), ("Paper rose", "ef8fac"),
    ("Paper sky", "88caed"), ("Paper mint", "9ce4c1"), ("Paper lilac", "c3a6ed")]]
deep = kit.material("Wagon dark", "2a1420", .05, .7)
stop = kit.material("Signal stop", "ff2f3f", .0, .3, 2.4)
clear = kit.material("Signal clear", "46ffb0", .0, .3, 2.4)


def commit(name, at=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(kit.vertices, [], kit.faces)
    slots = list(dict.fromkeys(kit.finishes))
    for mat in slots:
        mesh.materials.append(mat)
    for f, mat, soft in zip(mesh.polygons, kit.finishes, kit.smooth):
        f.material_index = slots.index(mat)
        f.use_smooth = soft
    assert not mesh.validate(verbose=True), name
    assert all(tri.area > 1e-10 for tri in mesh.loop_triangles), f"{name}: collapsed triangle"
    obj = bpy.data.objects.new(name, mesh)
    obj.location = kit.point(at)
    bpy.context.collection.objects.link(obj)
    print(name, len(mesh.loop_triangles), "triangles", len(slots), "materials")
    for buffer in (kit.vertices, kit.faces, kit.finishes, kit.smooth):
        buffer.clear()
    return obj


def inlay(p, shape, mat):
    """Flush marquetry on the platform face, wound towards the passengers."""
    surface([(p[0]+x, p[1]+y, p[2]) for x, y in shape], [range(len(shape))], mat)


def glint(p, r):
    inlay(p, [(0, r), (-.16*r, .22*r), (-.68*r, 0), (-.16*r, -.22*r),
              (0, -r), (.16*r, -.22*r), (.68*r, 0), (.16*r, .22*r)], gold)


def mountain_panel(x, y):
    # The moving leaf has only 14 mm clearance. Enamel, moon and mountains
    # build up in thin layers, all below the leaf's back plane (1.245 m).
    side = 1 if x > 0 else -1
    z = SKIN+.044
    inlay((x, y, z), rounded(.80, 1.66, .395, 6), ink)
    for dx, dy, r in ((-.26,.44,.054), (.18,.16,.074), (.29,.34,.033),
                      (-.14,.68,.034), (-.08,.22,.033)):
        glint((x+side*dx, y+dy, z+.002), r)
    # Two circular arcs meet at the horns. Use a single face so each tip
    # stays sharp without doubling vertices on the inner curve.
    moon = []
    for i in range(17):
        a = pi/3+i*pi/12
        moon.append((.15*cos(a), .15*sin(a)))
    for i in range(1, 8):
        a = 4*pi/3-i*pi/12
        moon.append((.15+.15*cos(a), .15*sin(a)))
    inlay((x+side*.048, y+.46, z+.002), [(side*u,v) for u,v in moon[::side]], gold)
    # A far summit in bronze, two folds of alpine snow and a lake below.
    for dz, paint, shape in [
            (.003, brass, [(-.38,-.22),(-.13,.14),(.09,-.11),(.20,.04),(.38,-.22)]),
            (.005, teal, [(-.383,-.225),(-.13,.085),(.09,-.16),(.20,-.017),(.383,-.225)]),
            (.006, gold, [(-.225,.004),(-.13,.14),(-.023,.018),(-.11,.049),(-.154,.009),(-.164,.04)])]:
        inlay((x, y, z+dz), [(side*u, v) for u,v in shape[::-side]], paint)
    for i, w in enumerate((.74, .55, .38, .24)):
        inlay((x, y-.26-.062*i, z+.003), rounded(w, .021, 0), gold if i == 0 else brass)
    glint((x, y-.623, z+.003), .099)


def wall(x0, x1, y0, y1, side):
    w, h = x1-x0, y1-y0
    p = ((x0+x1)/2, (y0+y1)/2, side*(SKIN-.03))
    box(p, (w, h, .10), teal)
    for rim, mat, dz in [(.10, gold, .054), (.135, teal, .062)]:
        plate((p[0], p[1], side*(SKIN-.03)+side*dz), rounded(w-2*rim, h-2*rim, .12), .018, mat)
    if side > 0:
        mountain_panel(p[0], p[1])


def axle(x):
    # A simpler tread on the far rail leaves room for the platform-side
    # spokes and suspension. Match the Pullman's gauge and hub profile.
    disk((x,.46,-.99), Z, .46, .26, ink, 20)
    disk((x,.46,-1.127), Z, .408, .028, brass, 20)
    disk((x,.46,-1.14), Z, .35, .032, wine, 20)
    disk((x,.46,-1.17), Z, .125, .1, ink, 10)
    disk((x,.46,.99), Z, .46, .26, ink, 28, .035)
    disk((x,.46,1.126), Z, .43, .044, gold, 28, .012)
    disk((x,.46,1.15), Z, .367, .018, wine, 28)
    disk((x,.46,1.178), Z, .132, .07, brass, 14)
    disk((x,.46,1.222), Z, .076, .035, ink, 10)
    hub = V((x, .46, 1.162))
    for i in range(10):
        a = tau*i/10
        u = X*cos(a)+Y*sin(a)
        v = Z.cross(u)
        surface([hub+u*r+v*w for r,w in ((.12,-.015),(.367,-.034),(.367,.034),(.12,.015))],
                [(0,1,2,3)], brass)
    rod((x, .46, -.98), (x, .46, .98), .097, ink, 8)
    # Spring leaves and axle keepers tucked into the solebar.
    for i in range(3):
        box((x, .785+i*.054, 1.238), (.59+i*.17,.036,.052), brass)
    for side in SIDES:
        box((x+.344*side, .895, 1.248), (.075,.29,.074), teal)
        disk((x+.344*side, .96, 1.289), Z, .034, .018, gold, 8)


def body():
    box((0, .89, 0), (2*HALF+.1, .33, 2.44), ink, .08)
    box((0, 1.075, 0), (2*HALF+.02, .09, 2.50), brass, .02)
    for x in (-1.62, 1.62):
        axle(x)
    for k in SIDES:
        disk((k*(HALF+.10), .79, 0), X, .17, .20, ink, 12)
        for z in (-.66, .66):
            disk((k*(HALF+.09), .93, z), X, .13, .18, brass, 14, .02)
    # Closed back, open front. End walls carry a lit fanlight.
    third = 2*HALF/3
    for i in range(3):
        wall(-HALF+i*third, -HALF+(i+1)*third, FLOOR, HEAD+.24, -1)
    for k in SIDES:
        wall(min(k*HALF, k*(DOOR+.06)), max(k*HALF, k*(DOOR+.06)), FLOOR, HEAD+.24, 1)
        box((k*(HALF-.05), (FLOOR+HEAD+.24)/2, 0), (.12, HEAD+.24-FLOOR, 2.32), wine, .02)
        fan = [(.62*cos(i*pi/14), .52*sin(i*pi/14)) for i in range(15)]
        plate((k*(HALF+.015), 2.62, 0), fan, .03, light, -Z*k, Y)
        pipe([(k*(HALF+.03), 2.62+.52*sin(i*pi/14), .62*cos(i*pi/14)) for i in range(15)], .03, gold)
        rod((k*(HALF+.03), 2.62, -.62), (k*(HALF+.03), 2.62, .62), .03, gold)
        for z in (-.31, 0, .31):
            rod((k*(HALF+.035), 2.62, z), (k*(HALF+.035), 2.62+.48*(1-abs(z)*.6), z*1.4), .016, gold, 5)
        for s in SIDES:
            box((k*(HALF-.02), (FLOOR+HEAD+.24)/2, s*(SKIN-.02)), (.16, HEAD+.28-FLOOR, .16), brass, .03)
            rod((k*(HALF+.10), 1.3, s*.98), (k*(HALF+.10), 2.5, s*.98), .022, gold, 6)
        # Jamb of the doorway and its marquee bulbs.
        box((k*(DOOR+.04), (FLOOR+HEAD)/2, SKIN-.02), (.10, HEAD-FLOOR+.02, .17), gold, .025)
        for i in range(6):
            disk((k*(DOOR+.04), FLOOR+.2+i*.345, SKIN+.075), Z, .032, .03, bulb, 8)
    box((0, HEAD+.12, SKIN-.02), (2*DOOR+.18, .26, .17), wine, .03)
    for i in range(7):
        disk(((i-3)*.33, HEAD+.12, SKIN+.075), Z, .034, .03, bulb, 8)
    # Lit hold, seen through the doorway.
    box((0, 2.2, -1.02), (2*HALF-.3, 2.1, .05), wood)
    for x in (-1.9, -.95, 0, .95, 1.9):
        box((x, 2.2, -.985), (.05, 2.1, .03), brass)
    for y in (1.34, 2.43, 3.02):
        box((0, y, -.956), (4.4, .05, .045), brass)
    for x in (-1.425, -.475, .475, 1.425):
        # Leather mail pockets below the rack, with little brass pulls.
        for i in range(3):
            y = 1.54+i*.336
            inlay((x, y, -.98), rounded(.83, .295, .04, 2), ink)
            inlay((x, y, -.971), rounded(.76, .23, .035, 2), wine)
            box((x, y, -.931), (.201, .052, .09), brass)
        for j in range(-1, 2):
            dx = x+j*.285
            box((dx, 2.72, -.967), (.024, .56, .042), brass)
            inlay((dx, 2.72, -.99), rounded(.24, .48, 0), ink)
    box((0, FLOOR+.02, 0), (2*HALF-.3, .05, 2.2), wood)
    for x in (-.62, .62):
        disk((x, HEAD+.10, -.2), Y, .15, .10, brass, 16, .02)
        disk((x, HEAD+.03, -.2), Y, .115, .09, bulb, 16, .02)
    # Door rails, running boards and a barrel roof like the coaches.
    rod((-HALF, HEAD+.30, SKIN+.08), (HALF, HEAD+.30, SKIN+.08), .032, gold)
    rod((-HALF, FLOOR-.01, SKIN+.10), (HALF, FLOOR-.01, SKIN+.10), .028, gold)
    box((0, HEAD+.30, 0), (2*HALF+.06, .12, 2.42), brass, .02)
    roof(0, HEAD+.36, 2*HALF+.12, 1.36, .50, wine)
    for x in (-1.5, 0, 1.5):
        disk((x, HEAD+.92, 0), Y, .17, .18, brass, 14, .03)
        disk((x, HEAD+1.02, 0), Y, .23, .05, gold, 14, .015)
    commit("Wagon")


def door(k):
    w, h = DOOR-.01, HEAD-FLOOR+.14
    box((0, h/2, 0), (w, h, .07), wine, .025)
    plate((0, h/2, .036), rounded(w-.14, h-.14, .10), .02, gold)
    plate((0, h/2, .044), rounded(w-.19, h-.19, .08), .02, wine)
    ring((0, h*.60, .06), Z, .30, .028, gold, 28)
    disk((0, h*.60, .055), Z, .29, .02, teal, 24)
    # Embossed mail star. Each point catches light on one of its facets.
    pts = [(0, h*.60, .123)]
    for i in range(10):
        a = pi/2+i*pi/5
        r = .246 if i%2 == 0 else .115
        pts.append((r*cos(a), h*.60+r*sin(a), .064))
    for i in range(10):
        surface([pts[0],pts[i+1],pts[(i+1)%10+1]], [(0,1,2)], brass if i%2 else gold)
    # Paired falling comets in the same two metals; no per-scrap material
    # slots on the doors. Keep the centre seam free for the opening cue.
    for j in range(-2, 3):
        dx = .128*j
        i = abs(j)
        top = .915+i*.021
        tail = .22+i*.092
        inlay((dx, 0, .061), [(-.008, tail+.082), (.008, tail+.082),
              (.023, top), (-.023, top)], brass)
        glint((dx, tail+.078, .063), .095-.01*i)
    glint((0, 1.849, .062), .135)
    for s in SIDES:
        for i in range(3):
            x = s*(.109+.05*i)
            y = 1.81-i*.055
            inlay((x, y, .061), [(0, 0), (s*(.273-.068*i), .058),
                  (s*(.28-.068*i), .088), (0, .026)][::s], gold)
    grip = -k*(w/2-.128)
    for y in (.93,1.22):
        disk((grip, y, .075), Z, .056, .052, brass, 10)
    pipe([(grip,.93,.081),(grip,.956,.139),(grip,1.19,.139),(grip,1.22,.081)], .023, gold)
    for x in (-w*.3, w*.3):
        box((x, h+.013, .007), (.073, .086, .04), brass)
        disk((x, h+.06, .02), Z, .06, .05, brass, 12, .01)
        disk((x, h+.06, .049), Z, .024, .014, teal, 8)
    commit("DoorLeft" if k < 0 else "DoorRight", (k*DOOR/2, FLOOR, SKIN+.09))


def chute():
    """Hinged at the sill: lies folded up behind the doors until it drops."""
    # The tip crosses the door plane while the leaves are still opening.
    # Taper the shoulders to the available half-gap along the swing.
    edge = [(1.085, 0), (1.085, .205), (.938, .386), (.80, .78)]
    plate((0, 0, 0), edge+[(-x,y) for x,y in reversed(edge)], .045, brass)
    # At +1.95 radians about X, the -Z face points up. Leave the central
    # runway smooth and keep the folded guide lips clear of the paper.
    for k in SIDES:
        lip = edge+[(x-.045,y) for x,y in reversed(edge)]
        plate((0, 0, -.046), [(k*x,y) for x,y in lip[::k]], .078, gold)
        for i in range(3):
            box((k*(.385+.14*i), .39, -.023), (.028, .72, .016), gold)
    box((0, .758, -.008), (1.536, .043, .056), gold)
    commit("Chute", (0, FLOOR+.02, SKIN-.16))


def load():
    """A drift that fills the hold and spills against the doorway."""
    chance = random.Random(8)
    nx, nz = 26, 14
    w, d, h = 2*HALF-.42, 1.72, 1.72

    def top(i, j):
        x, z = i/nx*2-1, j/nz*2-1
        r = 1-.30*x*x-.12*(z+.2)**2
        return h*r*(.9+.07*sin(5*x+2*z)+.05*sin(11*x-7*z))

    def at(i, j):
        return V((w*(i/nx-.5), top(i, j), d*(j/nz-.5)))
    for i in range(nx):
        for j in range(nz):
            surface([at(i, j), at(i, j+1), at(i+1, j+1), at(i+1, j)], [(0, 1, 2, 3)], chance.choice(paper))
    # Break up the square grid exposed when the doors part. Perturb shared
    # points only once, keeping the top edge stitched to the drift.
    front = []
    for i in range(nx+1):
        edge = at(i, nz)
        row = []
        for k in range(9):
            dx = chance.uniform(-.34, .34) if 0 < i < nx else 0
            dy = chance.uniform(-.32, .32) if k else 0
            row.append((edge.x+w*dx/nx, edge.y*(k+dy)/9, edge.z-chance.uniform(0, .078)))
        front.append(row+[edge])
    for a, b in zip(front, front[1:]):
        for k in range(9):
            surface([a[k], b[k], b[k+1], a[k+1]], [(0, 1, 2, 3)], chance.choice(paper))
    for i in range(420):  # Loose scraps break the grid up.
        if chance.random() < .25:
            p = at(chance.uniform(0, nx), chance.uniform(0, nz))+Y*.03
            n = V((chance.uniform(-.5, .5), 1, chance.uniform(-.5, .5)))
        else:
            q = at(chance.uniform(0, nx), nz)
            p = V((q.x, q.y*chance.uniform(.07, 1), q.z+.013))
            n = V((chance.uniform(-.6, .6), chance.uniform(-.2, .8), 1))
        n.normalize()
        u = n.orthogonal().normalized()
        u.rotate(Matrix.Rotation(chance.uniform(0, tau), 3, n))
        t = n.cross(u)
        a, b = chance.uniform(.051, .084), chance.uniform(.023, .047)
        surface([p-u*a-t*b, p+u*a-t*b, p+u*a+t*b, p-u*a+t*b], [(0, 1, 2, 3)], chance.choice(paper))
    commit("Load", (0, FLOOR+.04, -.02))


def signal():
    disk((0, .07, 0), Y, .30, .14, ink, 20, .03)
    disk((0, .17, 0), Y, .22, .08, brass, 20, .02)
    turned((0, 0, 0), Y, [(.13, .2), (.095, .9), (.075, 1.1), (.062, 3.5)], teal, 16)
    for y in (.95, 2.2, 2.95):
        disk((0, y, 0), Y, .105, .07, gold, 16, .015)
    for k in SIDES:
        # Fluted brass standards and the cast shoulders of the lamp box.
        rod((k*.069, .96, .042), (k*.050, 2.95, .04), .012, brass, 6)
        pipe([(k*.066,2.80,0), (k*.19,2.99,0), (k*.19,3.13,0)], .024, gold)
    box((0, 3.66, 0), (.50, 1.14, .20), ink, .06)
    plate((0, 3.66, .102), rounded(.44, 1.08, .10), .02, gold)
    plate((0, 3.66, .110), rounded(.40, 1.04, .09), .02, ink)
    for y in (3.40, 3.92):
        ring((0, y, .13), Z, .165, .022, gold, 24)
        # A hooded lens, dark until its lamp is lit.
        hood = [(.185*cos(a), .185*sin(a)) for a in [pi*(i/10) for i in range(11)]]
        for i in range(10):
            a, b = hood[i], hood[i+1]
            for grow, order in ((1.05, (0, 1, 2, 3)), (1.0, (3, 2, 1, 0))):
                surface([(a[0]*grow, y+a[1]*grow, .13), (b[0]*grow, y+b[1]*grow, .13),
                         (b[0]*grow, y+b[1]*grow, .34), (a[0]*grow, y+a[1]*grow, .34)], [order], brass)
            surface([(a[0], y+a[1], .34), (a[0]*1.05, y+a[1]*1.05, .34),
                     (b[0]*1.05, y+b[1]*1.05, .34), (b[0], y+b[1], .34)], [(0,1,2,3)], gold)
        for k in SIDES:
            box((k*.19, y, .234), (.026,.026,.223), gold)
        disk((0, y, .118), Z, .15, .02, deep, 20)
    # Cap the finial with a tiny flat crown to keep the tip nondegenerate.
    turned((0, 4.23, 0), Y, [(.13, 0), (.10, .07), (.03, .16), (.05, .22), (.008, .34)], gold, 12)
    commit("Signal")
    disk((0, 0, 0), Z, .145, .03, stop, 20, .012)
    commit("Stop", (0, 3.92, .14))
    disk((0, 0, 0), Z, .145, .03, clear, 20, .012)
    commit("Clear", (0, 3.40, .14))


for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
body()
for side in SIDES:
    door(side)
chute()
load()
wagon = list(bpy.context.collection.objects)
signal()
path = OUT / "express_freight.glb"
assert 'FINISHED' in bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_yup=True,
    export_materials='EXPORT', export_normals=True, export_texcoords=False, export_animations=False,
    export_cameras=False, export_lights=False)
print(path.name, path.stat().st_size, "bytes")

if RENDER:
    for o in bpy.context.collection.objects:
        if o not in wagon:
            o.location.x += 3.6
    bpy.data.objects["DoorRight"].location.x += 1.0
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x, scene.render.resolution_y = 1400, 900
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (.35, .4, .55, 1)
    scene.world = world
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", 'SUN'))
    sun.data.energy = 3
    sun.rotation_euler = (.8, .2, .5)
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.location = (3.4, -9.5, 3.6)
    cam.rotation_euler = (V((.7, 0, 2.3))-cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 38
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.filepath = RENDER
    bpy.ops.render.render(write_still=True)
