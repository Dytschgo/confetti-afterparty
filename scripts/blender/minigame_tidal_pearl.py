"""Pearl Current kit. Blender 5.3 -b --factory-startup -P this_file [-- proof.png].

Every mesh is in local Godot metres, around its mechanical origin. The proof
is assembled AFTER export so its staging, lights and camera never enter play.
"""
from math import cos, sin, pi, tau, sqrt, hypot, radians
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_tidal_reef import Kit, V, X, UP, Z, bez, finish, reset, report, taper

OUT = Path(__file__).resolve().parents[2] / "assets/props/minigames/tidal_pearl.glb"
reset()
gold = finish("Honey brass", "e99936", .68, .24, .13)
edge = finish("Polished fillet", "ffe098", .58, .19, .27)
ink = finish("Petrol enamel", "092643", .35, .27, .08)
aqua = finish("Peacock lacquer", "07869b", .34, .23, .2)
foam = finish("Sea fire", "67ffe8", .12, .2, 1.1)
ice = finish("Tide glass", "64e4ff", .16, .09, .26, .38, True)
opal = finish("Opal sparks", "fff6d9", .15, .14, 1.15)
rose = finish("Sunrise coquina", "fa637b", .26, .3, .22)
satin = finish("Apricot mantle", "ffb095", .18, .26, .29)
nacre = finish("Lilac nacre", "ffd7ec", .24, .22, .33)
violet = finish("Sea lavender", "8552ac", .07, .56, .16)
rock = finish("Reef basalt", "153762", .04, .66, .14)
jade = finish("Colony teal", "117275", .07, .56, .18)
parts = {}


def kit(*materials):
    k = Kit()
    k.mats.extend(materials)
    return k


def save(k, name):
    parts[name] = k.build(name)
    return parts[name]


def pearl():
    # A pale interference wash underneath a raised, chambered spiral.
    lustre = finish("Mother of pearl", "ffffff", .19, .13, .3)
    k = kit(lustre, gold, opal, aqua)
    k.ellipsoid(V(), (.19,) * 3, 0, 48, 28)
    skin = len(k.v)

    def point(t, inset=0):
        a = 1.69 * tau * t - .45
        r = .012 + .134 * t**1.7 - inset
        return V((r * cos(a), r * sin(a), sqrt(.19**2 - r*r)))

    k.tube([point(j/100) for j in range(101)], taper(.003, .009, 101), 1, 7)
    for j in range(9):
        t = .57 + j * .053
        k.tube([point(t - .035 * u, .042 * u) for u in (0, .3, .65, 1)],
               [.0045, .0035, .0025, .001], 1, 5)
    k.ellipsoid(point(0), (.012, .012, .007), 3)
    for x, y, r in [(-.092, .105, .023), (-.056, .135, .009)]:
        normal = V((x, y, sqrt(.19**2 - x*x - y*y))).normalized()
        u = normal.cross(UP).normalized()
        k.ellipsoid(normal * .19, (r, r * 1.18, .004), 2, axes=(u, normal.cross(u), normal))
    assert max(p.length for p in k.v) <= .2
    obj = save(k, "NautilusPearl")
    colors = obj.data.color_attributes.new(name="Orient", type='BYTE_COLOR', domain='POINT')
    for i, p in enumerate(k.v):
        n = p.normalized()
        phase = 7 * n.z + 1.6 * n.y + n.x
        colors.data[i].color = (1 - .36 * (1 + sin(phase)), .77 + .22*cos(phase),
                                .91 + .09*sin(phase + .6), 1) if i < skin else (1, 1, 1, 1)
    nodes = lustre.node_tree
    tint = nodes.nodes.new('ShaderNodeVertexColor')
    tint.layer_name = "Orient"
    nodes.links.new(tint.outputs["Color"], nodes.nodes.get("Principled BSDF").inputs["Base Color"])


def shell(sign):
    # Two matching hollow valves. Origin on the hinge pin, +Z to the lip.
    # A fluted perimeter fades into a smooth deep pocket for the 0.2 m ball.
    k = kit(rose, satin, nacre, gold, edge, opal)
    count = 130

    def wall(a, t, outer):
        s = sin(t)
        flute = (.5 + .5 * cos(13*a)) * s**3
        dist = s * (.963 + .064 * flute)
        x = .557 * dist * sin(a) * (1 + .15*s*cos(a))
        z = .374 + .287 * dist * cos(a)
        h = (.242 if outer else .214) * cos(t) + .015
        h += flute * (.028 if outer else .014) * cos(t)
        return V((x, sign*h, z))

    # Single closed surface, with the inner and outer loops sharing a lip.
    angles = [tau*j/count for j in range(count)]
    rows = [[wall(0, 0, True)]]
    for i in range(1, 25):
        rows.append([wall(a, pi * min(i, 24-i) / 24, i <= 12) for a in angles]
                    if i != 24 else [wall(0, 0, False)])
    k.rings(rows, 0)
    for i in range(len(k.m)):
        row, col = divmod(i, count)
        ridge = col % 10 in (0, 1, 8, 9)
        k.m[i] = (1 if ridge else 0) if row < 12 else (2 if ridge or row > 20 else 1)
    k.loop(rows[12], .012, 3, 7)
    for j in range(13):
        a = tau*j/13
        # Inlaid wedges pick out the crests, and pearl studs mark each lobe.
        ridge = [wall(a, .18 + 1.36*i/13, True) for i in range(14)]
        k.tube(ridge, taper(.002, .008, 14), 4, 5)
        jewel = wall(a, 1.42, False)
        k.ellipsoid(jewel, (.015, .014, .015), 5, 8, 5)
        if sign > 0:
            k.tube([wall(a + pi/13, .32 + 1.2*i/11, False) for i in range(12)],
                   taper(.003, .008, 12), 4, 5)
    if sign < 0:
        k.cyl(V(), .022, .46, 3, X, 24)
        for side in (-1, 1):
            k.rbox((.16*side, -.029, .081), (.072, .032, .13), 3, .01)
            k.cyl(X * (.164 * side), .049, .116, 3, X, 24)
            k.torus(X * (.214 * side), .043, .009, 4, X, 20)
            k.ellipsoid(X * (.229 * side), (.02, .034, .034), 5)
        # Gold foot seats the curved bowl on the shelf.
        k.lathe(Z*.374, [(.11, -.242), (.136, -.25), (.146, -.265), (.14, -.27),
                        (.08, -.27), (.078, -.25)], 3, 36, loop=True)
    else:
        k.lathe(V(), [(.024, -.098), (.042, -.098), (.042, .098), (.024, .098)], 3, 24, X, loop=True)
        k.rbox((0, .028, .078), (.139, .036, .103), 3, .01)
        for x in (-.082, .082):
            k.torus(X*x, .042, .006, 4, X, 20)
    assert min((p-Z*.374).length for p in k.v) > .21
    assert max(hypot(p.y, p.z) for p in k.v) < .707
    save(k, "ScallopLid" if sign > 0 else "ScallopCradle")


def gate():
    # Unit radius corresponds to the exact circle used by _collide_circle.
    k = kit(ink, gold, edge, aqua, foam)
    k.lathe(V(), [(0, -.36), (.88, -.36), (.99, -.25), (.99, .015),
                  (.94, .065), (.81, .065), (.775, -.055), (0, -.055)], 0, 48, Z)
    k.torus(Z*.045, .945, .044, 1, Z, 48)
    k.torus(Z*.064, .83, .021, 2, Z, 48)
    k.torus(-Z*.043, .58, .012, 3, Z, 36)
    for i in range(16):
        a = tau*i/16
        p = X*cos(a) + UP*sin(a)
        k.ellipsoid(p*.89+Z*.07, (.023,)*3, 2 if i % 4 else 4, 8, 5)
    k.cyl(Z*.051, .106, .23, 1, Z, 24)
    k.lathe(V(), [(0, .154), (.21, .154), (.213, .18), (.17, .214), (0, .214)], 1, 28, Z)
    k.torus(Z*.217, .156, .017, 2, Z, 24)
    k.ellipsoid(Z*.212, (.116, .116, .068), 4)
    assert max(hypot(p.x, p.y) for p in k.v) <= 1
    save(k, "BrassSpindleGate")

    k = kit(aqua, edge, foam)
    k.lathe(V(), [(.115, .006), (.19, .006), (.19, .13), (.115, .13)], 1, 24, Z, loop=True)
    for i in range(3):
        a = tau*i/3
        u = X*cos(a) + UP*sin(a)
        v = UP*cos(a) - X*sin(a)
        rings = []
        for j in range(15):
            t = j/14
            c = Z*.07 + u*(.15 + .52*t) + v*(.27*t*t - .13*sin(pi*t))
            w = .046 + .117*sin(pi*t)**.78
            rings.append([c + v*(w*cos(b)) + Z*(.045*sin(b) + .021*cos(b))
                          for b in (tau*m/10 for m in range(10))])
        k.rings(rings, 0, cap0=True, cap1=True)
        k.tube([row[0] for row in rings], .017, 1, 6)
        k.tube([row[5] for row in rings], .012, 1, 6)
        k.tube([row[2] for row in rings[3:-1]], taper(.021, .006, 11), 2, 6)
    assert all(.11 < hypot(p.x, p.y) < .77 and -.03 < p.z < .15 for p in k.v)
    save(k, "PivotFins")

    k = kit(ice, edge, foam, gold)
    k.torus(V(), .86, .105, 0, Z, 48, 10)
    for r in (.761, .961):
        k.torus(V(), r, .019, 1, Z, 48, 6)
    k.torus(Z*.09, .855, .018, 2, Z, 48, 5)
    for i in range(4):
        a = i*pi/2
        k.lathe(V(), [(.747, -.108), (.978, -.108), (.978, .108), (.747, .108),
                      (.747, -.108)], 3, 6, Z, arc=(a-.106, a+.106))
        k.ellipsoid(V((.86*cos(a), .86*sin(a), .11)), (.046, .046, .029), 2, 8, 5)
    save(k, "GlassConduit")

def garden():
    # Terraced reef with encrusting plate coral and luminous polyps.
    k = kit(rock, jade, aqua, violet, foam)
    for i, (x, r, h) in enumerate([(0, .316, 1.15), (-.28, .165, .66), (.26, .18, .43)]):
        layers = []
        for j in range(13):
            t = j / 12
            row = []
            for m in range(16):
                a = tau*m/16
                w = r * (1 - .41*t + .108*cos(5*a+i+t) + .063*sin(j*2+a*3))
                row.append(V((x + w*cos(a)+.042*sin(5*t+i),
                              h*t*(1 + .039*sin(a*3+j)), w*sin(a))))
            layers.append(row)
        k.rings(layers, 0, cap0=True, cap1=True)
        for j in range(4):
            t = (j + 1)/5
            p = V((x + .042*sin(5*t+i), h*t, 0))
            k.lathe(p, [(.54*r, -.069), (r*.97, -.029), (r*1.14, .002), (r*1.1, .024),
                        (r*.6, .033)], 1+(j+i)%3, 24, loop=True,
                    wobble=lambda a, y: .11*cos(5*a+j) + .055*sin(8*a))
            for b in range(5):
                a = .4 + b*.56
                d = r * (1.11+.11*cos(5*a+j)+.055*sin(8*a))
                k.ellipsoid(p+V((d*cos(a), .016, d*sin(a))), (.013,)*3, 4, 6, 4)
    save(k, "ReefPillar")

    k = kit(violet, rose, satin, foam, opal)
    k.lathe(V(), [(0, 0), (.116, 0), (.143, .07), (.11, .145),
                  (.178, .174), (.169, .19), (0, .18)], 0, 24)
    for j in range(22):
        a = j * 2.4
        u = X*cos(a) + Z*sin(a)
        v = Z*cos(a) - X*sin(a)
        r = .245 + .065*cos(j*3)
        tip = u*r + UP*(.397 + .081*sin(j*7)) + v*.045
        stem = bez(u*.071 + UP*.108, u*.28 + UP*.184, u*.12 + UP*.334 + v*.1, tip, 8)
        k.tube(stem, taper(.042, .015, 8), 1+j%2, 7)
        k.ellipsoid(tip, (.026, .035, .026), 3 if j%3 else 4, 8, 5)
    save(k, "SeaAnemone")


def hardware():
    # Roller track, in metres. The wheel centres are 0.100 above the
    # centreline (0.070 tread + 0.030 radius). Shoes sink into the sand.
    k = kit(ink, gold, edge, aqua, foam)
    k.cyl(V(), .03, 8.22, 1, X, 16)
    k.rbox((0,-.022,0), (8.24,.028,.125), 0, .009)
    for j in range(-12,13):
        x = j*.32
        k.rbox((x,-.012,.044), (.081,.036,.066), 1, .008, seg=1)
        k.cyl(V((x,-.008,.077)), .012, .008, 2 if j%3 else 4, Z, 8)
    for s in (-1,1):
        k.lathe(X*(s*4.08), [(.037,-.054),(.055,-.045),(.055,.028),(.045,.04)],
                3, 16, X*s)
    assert max(abs(p.x) for p in k.v) < 4.2 and max(p.y for p in k.v) < .058
    save(k, "RollerTrack")

    # Unit height. Telescoping suspension strut with a double ferrule and
    # polished piston, mounted behind the pearl's plane of travel.
    k = kit(ink, gold, edge, aqua)
    k.cyl(V(), .016, .97, 2, UP, 12)
    for s in (-1,1):
        k.lathe(V(), [(.021,.21),(.027,.23),(.027,.415),(.038,.45),(.041,.493)],
                1, 12, UP*s)
        k.cyl(UP*(s*.38), .029, .06, 3, UP, 12)
        k.cyl(UP*(s*.481), .047, .038, 0, UP, 12)
    save(k, "SuspensionStay")

    # Rounded shelf unit, scaled to each Rect2 by the stage.
    k = kit(ink, aqua, gold, edge, foam)
    k.rbox(V(), (.988, .945, .94), 0, .065)
    for y in (-.386, .386):
        k.rbox(UP*y, (1, .228, .969), 2, .039)
    k.rbox(Z*.466, (.935, .406, .04), 1, .015)
    for j in range(13):
        p = V(((j-6)*.07, 0, .484))
        k.ellipsoid(p, (.013, .091, .014), 3 if j%3 else 4, 8, 5)
    save(k, "CollectorShelf")

    k = kit(ink, aqua, gold, edge, foam)
    k.rbox(V(), (.646, .142, .304), 0, .047)
    k.rbox(UP*.079, (.68, .046, .322), 2, .017)
    k.rbox(Z*.146, (.357, .089, .022), 1, .009)
    for side in (-1, 1):
        wheel = V((.249*side, -.027, .156))
        k.cyl(wheel, .07, .048, 2, Z, 24)
        k.torus(wheel+Z*.024, .056, .008, 3, Z, 24)
        k.cyl(wheel+Z*.03, .031, .012, 0, Z)
        k.cyl(wheel+Z*.04, .015, .012, 4, Z)
    for j in range(-2, 3):
        k.bar(V((.055*j-.014, -.027, .163)), V((.055*j+.014, .027, .163)), .015, .013, 4)
    save(k, "JetCarriage")

    k = kit(ink, gold, edge, aqua, foam, rose)
    k.ellipsoid(V(), (.107,)*3, 1, 20, 12)
    k.torus(Z*.075, .072, .012, 2, Z, 24)
    k.ellipsoid(Z*.089, (.056, .056, .028), 3)
    k.lathe(V(), [(.079, .056), (.091, .119), (.052, .247), (.081, .283),
                  (.078, .31), (.052, .31), (.044, .268), (.05, .077)], 3, 24, loop=True)
    for y, r in [(.107, .091), (.139, .084), (.249, .055), (.285, .081), (.31, .08)]:
        k.torus(UP*y, r, .011, 1 if y < .3 else 2, UP, 24)
    k.torus(UP*.303, .08, .014, 5)
    k.cyl(UP*.302, .05, .008, 4, UP)
    for j in range(8):
        a = tau*j/8
        radial = X*cos(a) + Z*sin(a)
        k.tube([UP*y+radial*r for y,r in [(.138,.085),(.195,.069),(.249,.055)]],
               [.006,.004,.003], 2, 5)
    save(k, "JetNozzle")


def export():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    total = 0
    for name, obj in parts.items():
        tris, lo, hi = report(obj)
        print(f"{name}: {tris} tris, bounds {lo} .. {hi}", flush=True)
        total += tris
    print(f"Kit: {total} triangles", flush=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', export_yup=True,
                              export_materials='EXPORT', export_normals=True,
                              export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)


def proof(path):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 8
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1200, 740
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Aquarium")
    scene.world.color = (.045, .107, .18)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = 'AgX - Medium High Contrast'

    def pose(name, at, scale=1, pitch=0):
        obj = parts[name]
        obj.location = at[0], -at[2], at[1]
        obj.scale = (scale,)*3 if isinstance(scale, (int, float)) else (scale[0], scale[2], scale[1])
        obj.rotation_euler.x = radians(pitch)

    pose("CollectorShelf", (0, -.115, 0), (1.6, .23, 1))
    pose("ScallopCradle", (0, .27, -.374))
    pose("ScallopLid", (0, .27, -.374), pitch=-77)
    pose("NautilusPearl", (0, .29, 0))
    pose("ReefPillar", (-1.18, -.44, -.46), .87)
    pose("SeaAnemone", (-1.18, .51, -.46), .94)
    pose("BrassSpindleGate", (1.18, .49, -.23), .49)
    pose("PivotFins", (1.18, .49, -.23), .49)
    pose("GlassConduit", (1.18, .49, -.23), .6)
    pose("JetCarriage", (-.93, -.285, .47))
    pose("JetNozzle", (-.93, -.165, .47))
    parts["JetNozzle"].rotation_euler.z = -.47
    k = kit(finish("Backdrop", "124361", .03, .7))
    k.box((0, 0, -1.2), (10, 8, .15), 0)
    k.box((0, -.51, 0), (10, .15, 7), 0)
    k.build("Stage")
    for at, watts, col, size in [((-1.6, -2, 3.6), 170, (1, .8, .7), 2.3),
                                 ((2, -1, 1.5), 80, (.32, .79, 1), 1.5),
                                 ((0, .85, 2), 120, (.46, .95, 1), 1.3)]:
        bpy.ops.object.light_add(type='AREA', location=at)
        lamp = bpy.context.object
        lamp.data.energy, lamp.data.color, lamp.data.size = watts, col, size
        lamp.rotation_euler = (V((0, 0, .25))-lamp.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.camera_add(location=(.57, -5.2, 1.78))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (V((0, 0, .29))-cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 51
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


pearl()
shell(-1)
shell(1)
gate()
garden()
hardware()
export()
if "--" in sys.argv:
    proof(sys.argv[sys.argv.index("--") + 1])
