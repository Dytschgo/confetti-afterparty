"""Rooftop Circuit kit. Blender 5.3 --background --factory-startup --python
scripts/blender/minigame_neon_kart.py [-- --proof] writes the GLB and optionally
renders its re-import in the system temp directory. Game axes: +Y up, -Z forward.
"""
import sys
import tempfile
from math import cos, sin, tau, pi
from pathlib import Path

import bpy
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
import hero_winter_ocean_neon_w2 as kit
from hero_winter_ocean_neon_w2 import Model, X, Y, Z, SIDES, finish, point, rounded

OUT = HERE.parents[1] / "assets/props/minigames"
INK = finish("Carbon", "111528", .29, .38)
RUBBER = finish("Slick", "17192B", .04, .61)
SLATE = finish("Titanium", "445178", .52, .27, .09)
ALLOY = finish("Diamond cut", "C6DBF9", .76, .21, .19)
VIOLET = finish("Ultraviolet pearl", "6430DE", .34, .24, .17)
SUN = finish("Apricot enamel", "FF780F", .26, .24, .27)
MILK = finish("Porcelain", "FFEDD2", .18, .24, .26)
GOLD = finish("Marigold", "FFB21E", .33, .25, .64)
AQUA = finish("Ice arc", "19E6FF", .15, .18, 2.25)
PINK = finish("Pit lane", "FF175F", .08, .22, 1.9)
HOT = finish("Plasma", "C6FAFF", .04, .28, 3.0)
VISOR = finish("Smoked sapphire", "101840", .42, .12, .16)
ZERO = V((0, 0, 0))
RADIUS = .265
AXLES = {f"Wheel{end}{side}": V((s*.625, RADIUS, z))
         for end, z in (("F", -.62), ("R", .62)) for side, s in (("L", -1), ("R", 1))}
STEERING = V((0, .68, -.276))


def fairing(k, stations, mat):
    """Longitudinal stations of a rounded monocoque or intake."""
    k.loft([[(x+u, y+v, z) for u, v in rounded(w, h, r)]
            for z, x, y, w, h, r in stations], mat)


def chassis():
    k = Model()
    fairing(k, [(-1.025, 0, .19, .52, .115, .035), (-.32, 0, .207, .65, .18, .04),
                (-.19, 0, .212, .99, .19, .042), (.21, 0, .212, .99, .19, .04),
                (.33, 0, .205, .8, .165, .035), (.92, 0, .198, .79, .13, .026)], INK)
    for z in [-.62, .62]:
        k.rod((-.62, .265, z), (.62, .265, z), .042, SLATE)
        for s in SIDES:
            for shift in [-.14, .14]:
                k.rod((s*.235, .202, z+shift), (s*.553, .26, z), .019, ALLOY)
    # Splitter, lamp brows and twin ribs down the pointed nose.
    fairing(k, [(-1.12, 0, .158, 1.11, .07, .024), (-1.04, 0, .164, 1.48, .085, .03),
                (-.977, 0, .17, 1.45, .086, .03), (-.932, 0, .18, .55, .09, .025)], VIOLET)
    k.box((0, .166, -1.12), (1.06, .025, .014), AQUA, .006)
    fairing(k, [(-1.082, 0, .244, .37, .118, .04), (-.97, 0, .273, .454, .177, .061),
                (-.55, 0, .372, .53, .23, .086), (-.375, 0, .42, .596, .26, .087),
                (-.321, 0, .4, .58, .195, .065)], SUN)
    for s in SIDES:
        k.prism((s*.422, .245, -1.015), [(-.205, -.052), (.205, -.052),
                (.171, .045), (-.16, .077)], .104, INK, X*s, Y, .016)
        k.rod((s*.255, .281, -1.072), (s*.571, .254, -1.072), .017, HOT)
        k.rod((s*.463, .21, -1.071), (s*.576, .219, -1.071), .009, PINK)
        k.tube([(s*x, y, z) for x, y, z in [(.05, .304, -1.076), (.061, .364, -.97),
                (.087, .49, -.55), (.105, .553, -.375)]], [.018]*4, MILK)
        # Outboard side pods terminate before the swept tire envelope.
        fairing(k, [(z, s*x, y, w, h, .047) for z, x, y, w, h in [
            (-.293, .46, .253, .284, .173), (-.195, .478, .28, .386, .24),
            (.168, .475, .342, .416, .322), (.303, .477, .32, .34, .242)]], VIOLET)
        k.box((s*.502, .154, 0), (.355, .057, .578), SUN, .027)
        k.box((s*.674, .199, 0), (.022, .026, .412), AQUA, .009)
        k.prism((s*.681, .313, 0), [(-.16, -.062), (.135, -.062),
                (.085, .039), (-.19, .095)], .014, INK, -Z, Y)
        for i in range(4):
            z = .126 - .063*i
            k.rod((s*.691, .269, z), (s*.691, .345+i*.009, z+.038), .009, GOLD)
            k.rod((s*.375, .452+i*.0125, -.028+i*.044),
                  (s*.58, .453+i*.012, -.028+i*.044), .011, INK)
        k.tube([(s*.313, .337, -.433), (s*.352, .385, -.201),
                (s*.35, .483, .226), (s*.3, .595, .397)], [.024]*4, ALLOY)
    k.box((0, .506, -.368), (.395, .109, .12), INK, .044)
    for i in range(9):
        k.box(((i-4)*.033, .536, -.302), (.024, .017, .012), [AQUA, GOLD, PINK][i//3], 0)
    k.rod((0, .39, -.475), STEERING, .035, SLATE)
    k.box((0, .342, .659), (.824, .304, .539), VIOLET, .063)
    for i in range(6):
        k.box((0, .499, .519+i*.06), (.512, .027, .037), SLATE, .01)
    k.box((0, .177, .942), (.777, .105, .199), INK, .026)
    for i in range(-3, 4):
        k.box((.102*i, .163, 1.013), (.024, .103, .113), SLATE, .009)
    k.box((0, .481, .933), (.75, .058, .038), PINK, .016)
    return k


def bucket():
    k = Model()
    k.box((0, .352, .091), (.597, .115, .53), RUBBER, .053)
    up = V((0, .975, .222)).normalized()
    back = X.cross(up)
    k.prism((0, .63, .362), [(-.26, -.291), (.26, -.291), (.304, .075),
            (.195, .271), (-.195, .271), (-.304, .075)], .121, INK, X, up, .021)
    for i in range(5):
        k.prism(V((0, .63, .362))+up*(i*.057-.154)-back*.071,
                rounded(.451, .049, .018), .051, SLATE, X, up, .008)
    for s in SIDES:
        k.prism((s*.274, .498, .16), [(-.171, -.11), (.271, -.11),
                (.19, .033), (-.165, .194)], .076, VIOLET, -Z, Y, .021)
        path = [(s*.294, .397, -.112), (s*.292, .537, -.036), (s*.292, .718, .331),
                (s*.21, .866, .384), (s*.157, .90, .398)]
        k.tube(path, [.012]*5, GOLD)
    k.box((0, .847, .395), (.382, .147, .133), SLATE, .052)
    return k


def steering():
    k = Model()
    k.ring(ZERO, .181, .025, RUBBER, Z, 36)
    for i in range(3):
        t = tau*i/3 - pi/2
        k.rod(ZERO, (X*cos(t)+Y*sin(t))*.18, .017, ALLOY)
    k.disk(ZERO, .058, .067, INK, Z, 16)
    k.disk(Z*.037, .035, .012, GOLD, Z, 12)
    k.box((0, .18, 0), (.038, .053, .056), AQUA, .01)
    return k


def pilot():
    k = Model()
    k.oval((0, .629, .083), (.221, .254, .163), VIOLET, 20, 12)
    for s in SIDES:
        k.rod((s*.151, .588, .046), (s*.147, .482, -.193), .092, INK)
        k.rod((s*.161, .716, .088), (s*.244, .58, -.065), .077, SUN)
        k.rod((s*.244, .58, -.065), (s*.181, .68, -.276), .059, VIOLET)
        k.oval((s*.181, .68, -.276), (.066, .073, .059), RUBBER)
        k.rod((s*.194, .663, -.239), (s*.2, .65, -.211), .062, MILK)
        k.rod((s*.08, .566, -.055), (s*.138, .79, .018), .023, GOLD)
    # Ceramic helmet with a continuous smoked band and wraparound light signature.
    c = V((0, 1.022, .063))
    k.turn(c, [(.166, -.234), (.239, -.173), (.25, -.11), (.249, .089),
               (.232, .156), (.185, .213), (.119, .244), (.048, .26)], MILK, Y, 40)
    k.turn(c, [(.236, -.172), (.25, -.139), (.263, -.072), (.264, .051),
               (.247, .117)], VISOR, Y, 40)
    k.ring(c-Y*.125, .252, .009, AQUA, Y, 40)
    k.ring(c+Y*.109, .249, .012, SUN, Y, 40)
    for s in SIDES:
        k.disk(c+X*s*.254, .105, .049, INK, X)
        k.ring(c+X*s*.281, .077, .009, GOLD, X, 24)
        k.disk(c+X*s*.283, .052, .016, VIOLET, X)
        k.oval(c+V((s*.093, -.013, -.248)), (.025, .052, .012), AQUA)
        k.rod(c+V((s*.119, .025, .235)), c+V((s*.056, -.027, .261)), .014, PINK)
    k.disk(c+Y*.259, .054, .011, SUN, Y, 20)
    return k


def spoiler():
    k = Model()
    for s in SIDES:
        k.prism((s*.294, .642, .784), [(-.18, .159), (-.05, .159),
                (.149, -.166), (.045, -.166)], .047, ALLOY, -Z, Y, .01)
        k.prism((s*.673, .823, .887), [(-.183, -.074), (.139, -.083), (.198, .003),
                (.035, .113), (-.185, .13)], .048, SUN, -Z, Y, .012)
        k.rod((s*.697, .918, 1.04), (s*.697, .909, .893), .011, PINK)
    k.prism((0, .827, .88), [(-.16, -.028), (.185, -.067), (.183, -.013),
            (-.16, .051)], 1.331, VIOLET, -Z, Y)
    k.box((0, .856, 1.044), (1.28, .026, .015), PINK, .005)
    for s in SIDES:
        for i in range(5):
            for j in range(2):
                if (i+j)%2:
                    k.prism((s*(.29+i*.078), .872-j*.014, .994-j*.079),
                            rounded(.077, .077, .002, 1), .006, MILK, X, V((0, .183, .983)).normalized())
    k.box((0, .831, 1.05), (.296, .139, .026), INK, .01)
    k.text("05", (0, .831, 1.068), .167, GOLD)
    return k


def thrusters():
    k = Model()
    for s in SIDES:
        c = V((s*.227, .336, .914))
        k.turn(c, [(.144, -.098), (.149, -.037), (.138, .039),
                   (.12, .101), (.097, .101), (.087, .062)], SLATE, Z, 24)
        k.disk(c+.071*Z, .096, .019, AQUA, Z)
        k.ring(c+.102*Z, .108, .012, AQUA, Z, 24)
        k.disk(c+.084*Z, .042, .014, HOT, Z)
        for i in range(10):
            a = tau*i/10
            d = X*cos(a)+Y*sin(a)
            k.rod(c+d*.145, c+d*.124+Z*.078, .009, ALLOY, count=6)
    return k


def wheel(side):
    k = Model()
    out = X*side
    # Tread grooves are recessed. No detail reaches past the rolling radius.
    tread = [(.154, -.127), (.223, -.127), (.249, -.119), (.26, -.102),
             (RADIUS, -.085)]
    for x in [-.059, 0, .059]:
        tread += [(RADIUS, x-.006), (.257, x-.004), (.257, x+.004), (RADIUS, x+.006)]
    tread += [(RADIUS, .085), (.26, .102), (.249, .119), (.223, .127),
              (.18, .127), (.164, .116), (.154, .108)]
    k.turn(ZERO, tread, RUBBER, out, 48, True)
    k.disk(ZERO, .161, .187, SLATE, out, 24)
    k.ring(out*.124, .172, .009, AQUA, out, 36)
    k.ring(out*.127, .215, .004, SLATE, out, 36)
    k.disk(out*.099, .137, .012, INK, out, 24)
    for i in range(6):
        a = i*tau/6
        r = Y*cos(a)+Z*sin(a)
        v = out.cross(r)
        k.prism(out*.116, [(.037, -.018), (.155, -.041), (.156, -.003),
                (.047, .019)], .026, ALLOY, r, v, .004)
        k.disk(out*.136+r*.053, .008, .009, GOLD, out, 6)
        if i == 0:
            k.rod(out*.129+r*.188, out*.129+r*.23, .009, SUN)
    k.disk(out*.133, .043, .038, SUN, out, 8)
    k.disk(out*.154, .025, .009, INK, out, 6)
    return k


def curb(s):
    k = Model()
    neon = AQUA if s < 0 else PINK
    # Normalized one-metre modules, stretched along the two sampled edge lines.
    k.prism((0, 0, 0), [(4.2, -.16), (4.61, -.16), (4.61, .117),
                         (4.29, .117), (4.2, .01)], 1, INK, X*s, Y)
    k.box((s*4.248, .076, 0), (.052, .048, 1), neon, 0)
    for i in range(2):
        k.box((s*4.382, .122, i*.5-.25), (.201, .024, .48), MILK if i else VIOLET, 0)
    return k


def barrier(s):
    k = Model()
    k.prism((0, 0, 0), [(4.485, -.32), (4.71, -.32), (4.71, .612),
                        (4.539, .612), (4.497, .495)], 1, SLATE, X*s, Y)
    k.box((s*4.493, .34, 0), (.029, .247, .939), INK, 0)
    k.box((s*4.624, .632, 0), (.176, .047, 1), AQUA if s < 0 else PINK, 0)
    for z in [-.22, .07]:
        k.prism((s*4.473, .336, z), [(-.117, -.074), (.041, -.074),
                (.132, .074), (-.026, .074)], .018, GOLD, -Z, Y)
    return k


def pylon():
    k = Model()
    k.box((0, .285, 0), (.312, 1.11, .266), INK, .052)
    k.box((0, .86, 0), (.273, .232, .236), VIOLET, .038)
    k.box((0, 1.021, 0), (.22, .099, .197), GOLD, .033)
    for s in SIDES:
        k.box((0, .44, .136*s), (.108, .52, .023), AQUA, 0)
    return k


def gantry():
    k = Model()
    for s in SIDES:
        k.box((s*4.64, 1.694, 0), (.499, 3.32, .566), INK, .077)
        k.box((s*4.64, 1.042, 0), (.636, .694, .685), VIOLET, .073)
        k.box((s*4.64, 1.353, 0), (.66, .074, .718), GOLD, .022)
        k.prism((0, 0, 0), [(3.04, 4.075), (4.386, 2.736), (4.89, 2.736),
                (4.89, 3.34), (3.725, 4.656), (3.04, 4.656)], .6, SLATE, X*s, Y, .061)
        for j in range(3):
            x = s*(3.64+.285*j)
            k.rod((x-.077*s, 4.323-.311*j, .326), (x+.113*s, 4.113-.311*j, .326),
                  .046, SUN, count=8)
        for j in range(4):
            k.disk((s*4.64, 1.64+j*.263, .295), .087, .04, SLATE, Z, 12)
            k.disk((s*4.64, 1.64+j*.263, .321), .059, .022, AQUA, Z, 12)
    k.box((0, 4.362, 0), (6.795, .612, .667), INK, .085)
    k.box((0, 4.675, 0), (6.666, .063, .539), VIOLET, .015)
    for s in SIDES:
        for j in range(4):
            k.prism((s*(1.95+.354*j), 4.387, .349), [(-.142, 0), (.01, -.176),
                    (.125, -.176), (-.018, 0), (.125, .176), (.01, .176)], .033,
                    GOLD if j == 0 else SLATE, s*X, Y)
    return k


def gate_lights():
    k = Model()
    for s in SIDES:
        path = [(s*4.395, 1.409, .218), (s*4.395, 2.77, .218), (s*3.096, 4.052, .218)]
        for a, b in zip(path, path[1:]):
            k.rod(a, b, .069, AQUA)
        k.rod((s*4.395, 1.411, -.224), (s*4.395, 2.751, -.224), .052, AQUA)
    k.box((0, 4.066, .307), (6.321, .092, .107), AQUA, .014)
    return k


def finish_crown():
    k = Model()
    k.prism((0, 4.975, 0), [(-2.923, -.292), (2.923, -.292), (2.548, .29),
            (-2.548, .29)], .401, VIOLET, X, Y, .052)
    k.text("START   /   FINISH", (0, 4.961, .222), .466, MILK, 3.18)
    for s in SIDES:
        for i in range(5):
            for j in range(3):
                k.box((s*(1.815+i*.163), 4.969+(j-1)*.163, .22),
                      (.161, .161, .027), MILK if (i+j)%2 else INK, 0)
    return k


def boost():
    pad, arrows = Model(), Model()
    for i in range(8):
        for j in range(6):
            pad.box(((j-2.5)*.575, 0, (i-3.5)*.487), (.575, .006, .483), INK, 0)
        for s in SIDES:
            pad.box((s*1.761, 0, (i-3.5)*.487), (.069, .006, .417), GOLD, 0)
            pad.box((s*1.546, .007, (i-3.5)*.487), (.083, .005, .286), VIOLET, 0)
    for z in [-1.073, 0, 1.073]:
        for s in SIDES:
            for j in range(4):
                x = .338*j
                arrows.prism((0, .011, z), [(x, x*.52-.564), (x+.338, (x+.338)*.52-.564),
                        (x+.338, (x+.338)*.52-.176), (x, x*.52-.176)], .006, AQUA, X*s, Z)
    return pad, arrows


def grid():
    k = Model()
    for i in range(22):
        for j in range(2):
            k.box(((i-10.5)*.362, 0, (j-.5)*.362), (.361, .006, .361),
                  MILK if (i+j)%2 else INK, 0)
    return k


def compass():
    k = Model()
    k.prism(ZERO, [(0, -.433), (.317, .234), (0, .103), (-.317, .234)], .081, GOLD, X, Z, .022)
    k.prism((0, .045, 0), [(0, -.237), (.137, .099), (0, .041), (-.137, .099)], .01, HOT, X, Z)
    return k


def proof():
    bpy.ops.import_scene.gltf(filepath=str(OUT / "neon_kart.glb"))
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 5
    scene.cycles.use_denoising = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x, scene.render.resolution_y = 1152, 768
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.029, .031, .097, 1)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    pieces = {o.name: o for o in scene.objects}
    for name, loc in AXLES.items():
        pieces[name].location = point(loc)
    pieces["SteeringWheel"].location = point(STEERING)
    pieces["SteeringWheel"].rotation_euler.x = -.58
    pieces["Compass"].hide_render = True
    for name in ["Gantry", "GateLights", "FinishCrown", "FinishGrid"]:
        pieces[name].location = point((0, .011 if name == "FinishGrid" else 0, -3.35))
    for name in ["BoostPad", "BoostChevrons"]:
        pieces[name].location = point((0, .009, -6.61))
    ground = Model()
    ground.box((0, -.13, 0), (9.4, .26, 40), finish("Night asphalt", "212B4C", .21, .46), 0)
    ground.build("Asphalt")
    for name in ["CurbL", "CurbR", "BarrierL", "BarrierR", "Pylon"]:
        orig = pieces[name]
        orig.hide_render = True
        for i in range(-9, 6):
            for s in (SIDES if name == "Pylon" else [0]):
                if s and i%3:
                    continue
                obj = orig.copy()
                scene.collection.objects.link(obj)
                obj.hide_render = False
                obj.location = point((s*4.64, 0, 1.5*i))
                if not s:
                    obj.scale.y = 1.5
    for where, color, energy, size in [((-3, 5, -2), (.56, .76, 1), 550, 4),
            ((3, 2.8, 2.1), (1, .235, .39), 275, 3), ((0, 6, 3), (1, .81, .66), 450, 5)]:
        bpy.ops.object.light_add(type='AREA', location=point(where))
        key = bpy.context.object
        key.data.color, key.data.energy, key.data.size = color, energy, size
        key.rotation_euler = (-key.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    for shot, eye, target, lens in [("kart", (2.83, 1.89, -3.44), (0, .552, -.05), 58),
                                    ("track", (1.37, 1.61, 3.83), (0, 1.764, -1.88), 22)]:
        cam.location = point(eye)
        cam.rotation_euler = (point(target)-cam.location).to_track_quat('-Z', 'Y').to_euler()
        cam.data.lens = lens
        scene.render.filepath = str(Path(tempfile.gettempdir()) / f"neon05_{shot}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    pad, arrows = boost()
    models = {"Chassis": chassis(), "BucketSeat": bucket(), "SteeringWheel": steering(),
              "Pilot": pilot(), "Spoiler": spoiler(), "Thrusters": thrusters(),
              **{name: wheel(-1 if p.x < 0 else 1) for name, p in AXLES.items()},
              "CurbL": curb(-1), "CurbR": curb(1), "BarrierL": barrier(-1), "BarrierR": barrier(1),
              "Pylon": pylon(), "Gantry": gantry(), "GateLights": gate_lights(),
              "FinishCrown": finish_crown(), "FinishGrid": grid(), "BoostPad": pad,
              "BoostChevrons": arrows, "Compass": compass()}
    OUT.mkdir(parents=True, exist_ok=True)
    kit.OUTPUT = OUT
    kit.export("neon_kart", models)
    if "--proof" in sys.argv:
        proof()
