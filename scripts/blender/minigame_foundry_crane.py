"""Ember Foundry crane, in trial metres (+Y up, +Z towards the player).

blender --background --factory-startup --python minigame_foundry_crane.py
Add -- --proof to reimport the GLB and render a temporary camera proof.
"""
import sys
import tempfile
from math import cos, sin, tau
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "assets/props/minigames/foundry_crane.glb"
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
from hero_foundry_orbital_aurora import (
    O, X, Y, Z, v, commit, point, material, bar, strut, rod, ring, turn, tube,
    disk, radial, gear, star, sweep, gold, edge, copper, jade, steel, ink, fire,
    light, aqua, molten, basalt, wine,
)

RAIL, FLOOR = 3.2, -2.4
RACK, SEAT = v(-4.3, -1.3), v(4.1, -.9)
HOME = v(-1.6, RAIL)
iron = material("Cast iron", "293243", .53, .34, .1)
rim = material("Blacked steel", "111426", .47, .27, .09)
patina = material("Verdigris enamel", "238489", .36, .24, .18)
bronze = material("Antique bronze", "aa5027", .52, .31, .14)
brick = [material("Refractory " + c, c, .06, .72, .15)
         for c in ("a6452f", "cc5a34", "843333")]
amber = material("Magnetic flux", "ff9819", .12, .22, .72)
glass = material("Sunfire core", "ff912b", .15, .16, 1.3)
target = material("Seat inlay", "ffd460", .33, .21, .72)


def part(name, at=O, parent=None):
    obj = commit(name)
    obj.parent = parent
    obj.location = point(at)
    return obj


def stud(c, r=.025, finish=edge):
    turn(c, Z, [(0, r), (.42*r, r), (.74*r, .62*r)], finish, 8)


def diamond(c, s, finish):
    bar(c, (s, s, .024), finish, radial(tau/8), radial(3*tau/8))


def bridge():
    # Both tracks carry a wheel on the outside shelf, above the hoist yoke.
    for side in (-1, 1):
        z = .185*side
        for y in (.136, .592):
            bar(v(0, y, z), (12.92, .124, .21), iron)
            bar(v(0, y+.055, z), (12.94, .023, .235), gold)
        bar(v(0, .176, .344*side), (12.75, .048, .134), steel)
        for i in range(24):
            x = -6 + i*.5
            a, b = (.198, .53) if i % 2 else (.53, .198)
            strut(v(x, a, z), v(x+.5, b, z), .078, .10, patina)
            if side > 0:
                strut(v(x, a, z+.054), v(x+.5, b, z+.054), .014, .012, gold)
    for i in range(25):
        x = -6+i*.5
        if i % 2 == 0:
            bar(v(x, .368), (.092, .48, .484), iron)
            diamond(v(x, .376, .257), .145, copper)
            diamond(v(x, .376, .271), .085, light)
        for y in (.129, .585):
            stud(v(x, y, .289), .033)
            if i < 24:
                stud(v(x+.25, y, .289), .021, copper)
    for side in (-1, 1):
        c = v(6.16*side, 0)
        bar(c+Y*.33, (.46, .78, 1.06), jade)
        for y in (.014, .676):
            bar(c+Y*y, (.54, .07, 1.12), gold)
        disk(c+v(0, .35, .544), .208, .065, iron, Z)
        ring(c+v(0, .35, .575), .194, .019, gold, Z, 24)
        star(c+v(0, .35, .58), .164, 8)
        bar(c+v(0, .39, -.82), (.48, .46, .68), iron)
    part("Gantry", Y*RAIL)

    # Outboard rear columns leave the entire swinging cargo lane open.
    for side in (-1, 1):
        c = v(6.16*side, 0, -1.08)
        bar(c+Y*2.9, (.35, 5.6, .35), iron)
        bar(c+v(0, 2.85, .177), (.205, 5.3, .036), jade)
        for s in (-1, 1):
            bar(c+v(.161*s, 2.86, .182), (.046, 5.35, .05), copper)
        for h, w, d, paint in ((.12, .87, .24, basalt), (.29, .68, .11, gold),
                               (.47, .55, .25, iron), (5.38, .55, .19, iron),
                               (5.53, .66, .11, gold), (5.65, .74, .14, patina)):
            bar(c+Y*h, (w, d, w), paint)
        for j in range(7):
            h = .69+.66*j
            bar(c+Y*h, (.433, .118, .445), bronze)
            stud(c+v(0, h, .221), .042)
            diamond(c+v(0, h+.32, .21), .12, gold)
        # Curved Venetian spandrel with paired scrolls and enamel roundel.
        for r, width, paint in ((1.28, .076, iron), (1.38, .021, gold)):
            tube([c+v(side*r*(cos(t*tau/48)-1), 5.64+r*(sin(t*tau/48)-1))
                  for t in range(13)], width, paint)
        for s in (-1, 1):
            tube([c+v(-side*(.39+.23*s+(.23-.008*i)*cos(i*tau/16)*s),
                      5.30+(.23-.008*i)*sin(i*tau/16), .064)
                  for i in range(22)], .024, copper, 6)
        disk(c+v(-.395*side, 5.30, .106), .148, .069, gold, Z)
        disk(c+v(-.395*side, 5.30, .146), .112, .02, patina, Z)
        diamond(c+v(-.395*side, 5.30, .163), .097, light)
        bar(c+v(-side*.78, 5.67, .44), (1.72, .128, .11), iron)
        bar(c+v(-side*.78, 5.67), (1.72, .128, .14), iron)
        bar(c+v(-side*1.57, 5.67, .22), (.108, .12, .58), iron)
        bar(c+v(-side*1.57, 5.95, .44), (.108, .6, .1), iron)
        bar(c+v(-side*1.57, 6.19, .68), (.108, .10, .46), iron)
    part("Piers", Y*FLOOR)

    # A continuous landing surface is needed in the mapped room too.
    bar(v(0, -.205, -.04), (14.4, .32, 3.68), iron)
    for i in range(24):
        x = -6.9+.60*i
        bar(v(x, -.026, -.04), (.592, .052, 3.68), basalt if i % 2 else iron)
        # The outer strips sit outside the playable lane.
        for z in (-1.74, 1.63):
            disk(v(x, .004, z), .042, .008, steel, Y, 8)
        stud(v(x, -.228, 1.8), .047, gold)
    for y, paint in ((-.084, copper), (-.318, rim)):
        bar(v(0, y, 1.814), (14.41, .054, .062), paint)
    part("LandingDeck", Y*FLOOR)


def hoist():
    bar(v(0, .029), (1.06, .058, 1.02), iron)
    bar(v(0, .024, .517), (1.09, .041, .026), gold)
    for s in (-1, 1):
        for side in (-1, 1):
            c = v(.36*s, .193, .459*side)
            bar(c, (.152, .32, .083), copper)
            bar(c+Z*(side*.044), (.088, .316, .02), gold)
        bar(v(.428*s, .144, .557), (.24, .143, .126), jade)
        for i in (-1, 0, 1):
            bar(v(.428*s+i*.064, .144, .622), (.026, .084, .018), edge)
        strut(v(.11*s, .205, .49), v(.33*s, .335, .49), .09, .06, iron)
    disk(v(0, .26, .518), .226, .172, iron, Z, 32)
    ring(v(0, .26, .602), .212, .019, gold, Z, 32)
    for s in (-1, 1):
        stud(v(.49*s, .024, .531), .02, steel)
    disk(v(0, .022), .096, .044, bronze)
    trolley = part("Trolley", HOME)

    for s, name in ((-1, "WestWheel"), (1, "EastWheel")):
        for side in (-1, 1):
            c = v(0, 0, side*.349)
            disk(c, .135, .115, rim, Z)
            disk(c+Z*(side*.062), .118, .024, steel, Z)
            disk(c+Z*(side*.169), .122, .056, iron, Z)
            ring(c+Z*(side*.197), .105, .013, gold, Z, 24)
            disk(c+Z*(side*.202), .051, .044, copper, Z, 8)
            if side > 0:
                for i in range(5):
                    stud(c+radial(tau*i/5)*.078+Z*.197, .014)
        part(name, v(s*.36, .335), trolley)
    disk(O, .182, .063, copper, Z, 32)
    for i in range(8):
        ray = radial(i*tau/8)
        strut(ray*.081+Z*.032, ray*.163+Z*.032, .03, .022, bronze)
    disk(Z*.042, .097, .031, rim, Z)
    disk(Z*.064, .071, .018, light, Z)
    diamond(v(0, .131, .056), .038, aqua)
    part("Winch", v(0, .26, .62), trolley)

    # A one-metre wire rope, pivot at the sheave. The helper stretches only Y.
    rod(O, -Y, .023, rim, 10)
    for k in range(3):
        sweep([[radial(tau*(i/14+k/3), X, Z)*.018 - Y*(i/56)
                + radial(j*tau/5, X, Z)*.009 for j in range(5)]
               for i in range(57)], steel)
    part("Cable", HOME).scale.z = 1.6


def magnet():
    # A level lifting shoe on a swivel. Local zero is the end of the rope.
    turn(O, Y, [(-.28, .364), (-.268, .41), (-.23, .414), (-.207, .405),
                (-.201, .29), (-.09, .29), (-.077, .346), (-.056, .315),
                (-.024, .152), (0, .071)], iron, 48)
    for j in range(4):
        ring(v(0, -.105-j*.027), .316, .014, copper, Y, 40)
    ring(-Y*.077, .334, .013, gold, Y, 40)
    ring(-Y*.253, .409, .009, edge, Y, 48)
    disk(-Y*.02, .105, .038, gold, Y)
    for j in range(12):
        ray = radial(j*tau/12, X, -Z)
        bar(ray*.34-Y*.15, (.048, .139, .032), bronze, Y.cross(ray), Y)
        disk(ray*.376-Y*.206, .019, .018, edge, Y, 8)
    bell = part("MagnetBell", HOME-Y*1.6)
    turn(O, Y, [(-.243, .417), (-.24, .42), (-.216, .42), (-.212, .411),
                (-.212, .405), (-.243, .405)], amber, 48, True)
    part("PolarityRing", O, bell)

    # Recessed enamel and gold rays leave the flat lifting face at +0.16.
    turn(O, Y, [(0, .548), (.012, .606), (.028, .614), (.134, .614),
                (.148, .606), (.16, .548), (.16, .524), (.146, .515)], gold, 48)
    disk(Y*.151, .515, .009, jade, Y, 48)
    for i in range(16):
        ray = radial(i*tau/16, X, -Z)
        tangent = Y.cross(ray)
        tip = .494 if i % 2 == 0 else .428
        sweep([[ray*r + tangent*w + Y*h for r, w in
                ((.27, -.034), (tip, 0), (.27, .034))]
               for h in (.153, .16)], edge)
    ring(Y*.15, .266, .01, gold, Y)
    for h in (.031, .13):
        ring(Y*h, .607, .012, edge, Y)
    ring(Y*.154, .568, .006, copper, Y)
    for i in range(16):
        ray = radial(i*tau/16, X, -Z)
        bar(ray*.607+Y*.08, (.06, .104, .025), bronze, Y.cross(ray), Y)
        disk(ray*.614+Y*.08, .022, .012, light, ray, 8)
    disc = part("SunDisc", RACK)
    turn(O, Y, [(.042, .618), (.049, .62), (.113, .62), (.12, .618),
                (.12, .61), (.042, .61)], glass, 48, True)
    disk(Y*.154, .255, .012, glass, Y, 48)
    part("SunGlass", O, disc)


def crate(c, ingots):
    # Stock trays below the cooling grid, completely outside the pickup sweep.
    bar(v(0, .042), (.69, .084, .89), iron)
    bar(v(0, .163), (.642, .188, .825), jade if ingots else wine)
    for s in (-1, 1):
        for d in (-1, 1):
            bar(v(.292*s, .158, .40*d), (.066, .27, .09), gold)
        for y in (.078, .23):
            stud(v(.29*s, y, .446), .019, iron)
        strut(v(.235*s, .092, .423), v(-.235*s, .227, .423), .036, .021, copper)
    bar(v(0, .281), (.69, .052, .898), iron)
    bar(v(0, .282, .451), (.699, .024, .014), gold)
    diamond(v(0, .158, .455), .112, gold)
    diamond(v(0, .158, .469), .067, jade if ingots else wine)
    if ingots:
        for j in range(2):
            for k in range(3-j):
                x = (k-1+j*.5)*.21
                sweep([[v(x+w*s, .307+j*.109+h, d*t)
                        for s, t in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
                       for w, d, h in ((.102, .411, 0), (.081, .365, .094),
                                       (.07, .352, .109))], gold if j else copper)
        part("IngotCrate", c)
    else:
        for i in range(4):
            disk(v(-.215+.14*i, .362, -.062), .064, .595, steel, Z, 12)
        gear(v(-.123, .392, .299), .148, 10)
        gear(v(.152, .376, .334), .101, 8)
        part("ScrapCrate", c)


def cooling_rack():
    bar(v(0, -1.029), (1.6, .142, 1.38), iron)
    for side in (-1, 1):
        for d in (-1, 1):
            c = v(.742*side, -.54, .595*d)
            bar(c, (.088, .92, .117), jade)
            for h in (-.337, .337):
                bar(c+Y*h, (.108, .074, .154), gold)
        bar(v(0, -.084, side*.643), (1.6, .132, .089), iron)
        bar(v(0, -.065, side*.691), (1.6, .024, .014), gold)
    for i in range(10):
        x = -.711+.158*i
        bar(v(x, -.042), (.124, .084, 1.31), bronze)
        stud(v(x, -.105, .689), .019)
    bar(v(0, -.17, .6), (1.51, .044, .099), fire)
    part("CoolingRack", RACK)
    for side in (-1, 1):
        crate(v(.352*side, -.958, .198)+RACK, side > 0)
    c = v(0, -.958, -.475)+RACK
    turn(O, Y, [(0, .146), (.31, .194), (.356, .22), (.36, .178), (.16, .14)], iron)
    ring(Y*.353, .201, .019, gold, Y, 28)
    disk(Y*.345, .176, .017, molten)
    for s in (-1, 1):
        ring(v(.216*s, .267), .056, .014, gold, Z, 14)
    part("Crucible", c)


def smelter():
    # Refractory brick courses flank the grate. Nothing projects above the seat.
    bar(-Y*.802, (1.55, 1.3, 1.325), rim)
    for row in range(6):
        y = -1.254+.184*row
        for side in (-1, 1):
            for j in range(4):
                bar(v(side*(.79), y, (j-1.5)*.32), (.105, .172, .307),
                    brick[(row+j)%3])
            width = .429 if row % 2 else .398
            bar(v(side*.504, y, .675), (width, .172, .112), brick[(row+(side+1))%3])
        bar(v(0, y, .672), (.69, .158, .054), fire if row % 2 else molten)
    for s in (-1, 1):
        for x in (.358, .746):
            bar(v(s*x, -.79, .739), (.085, 1.145, .112), bronze)
            for j in range(4):
                stud(v(s*x, -1.215+.289*j, .794), .032)
    for i in range(-2, 3):
        bar(v(i*.119, -.786, .758), (.041, 1.16, .063), iron)
    for y, w, h, d, paint in ((-1.426, 1.7, .148, 1.6, iron), (-1.343, 1.69, .04, 1.59, gold),
                               (-.219, 1.68, .097, 1.55, iron), (-.146, 1.7, .055, 1.6, copper),
                               (-.061, 1.68, .118, 1.56, jade)):
        bar(v(0, y), (w, h, d), paint)
    disk(v(0, -.763, .811), .252, .072, gold, Z, 32)
    disk(v(0, -.763, .854), .216, .024, jade, Z, 32)
    star(v(0, -.763, .871), .20, 12)
    disk(-Y*.015, .689, .026, iron, Y, 48)
    for i in range(12):
        ray = radial(i*tau/12, X, -Z)
        disk(ray*.656-Y*.009, .019, .018, gold, Y, 8)
    seat = part("SmeltingBay", SEAT)
    turn(O, Y, [(-.02, .612), (0, .612), (0, .544), (-.02, .544)], target, 48, True)
    for s in (-1, 1):
        for k in (0, 1):
            for sign in (-1, 1):
                strut(v(s*(.36+.235*k), -.075, .789),
                      v(s*(.47+.235*k), -.075+sign*.046, .789), .025, .018, target)
    part("SeatGuide", O, seat)


def proof():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    bpy.ops.import_scene.gltf(filepath=str(OUT))
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(Path(tempfile.gettempdir()) / "foundry_crane_proof.png")
    assert scene.world.node_tree
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.066, .041, .086, 1)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    for location, tint, power, size in [
        ((-4, 5, 5), (1, .75, .56), 950, 6),
        ((4, 3, 5), (.46, .80, 1), 660, 5),
        ((0, 4, -4), (1, .33, .10), 1500, 6),
    ]:
        bpy.ops.object.light_add(type="AREA", location=point(location))
        obj = bpy.context.object
        obj.data.color, obj.data.energy, obj.data.size = tint, power, size
        obj.rotation_euler = (-obj.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add(location=point((0, 1.25, 12.2)))
    cam = bpy.context.object
    cam.rotation_euler = (point((0, -.25, 0))-cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.sensor_fit = "VERTICAL"
    cam.data.lens = cam.data.sensor_height / (2 * (2**.5 - 1))
    scene.camera = cam
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    bridge()
    hoist()
    magnet()
    cooling_rack()
    smelter()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                              export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)
    if "--proof" in sys.argv:
        proof()
