"""Trackside kit of the Rooftop Circuit. Blender 5.3 --background --factory-startup
--python scripts/blender/neon_circuit.py [-- --proof=<dir>] writes neon_circuit.glb
and optionally renders the kit. Kart metres, +Y up, the race runs towards -Z.
"""
import sys
from math import cos, sin, tau, pi
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
import hero_winter_ocean_neon_w2 as kit
from hero_winter_ocean_neon_w2 import Model, X, Y, Z, SIDES, finish, rounded, point

OUT = HERE.parents[1] / "assets/props/minigames"
INK = finish("Carbon", "141A38", .25, .42)
NAVY = finish("Track navy", "27356B", .3, .36, .05)
SLATE = finish("Titanium", "53659A", .5, .3, .06)
MILK = finish("Porcelain", "FFEDD2", .1, .34, .22)
RED = finish("Kerb red", "F0304E", .1, .36, .2)
SUN = finish("Apricot enamel", "FF7F1C", .2, .3, .28)
GOLD = finish("Marigold", "FFB62A", .3, .28, .5)
TEAL = finish("Seat teal", "17909C", .1, .5, .1)
AQUA = finish("Ice arc", "19E6FF", .1, .2, 2.2)
PINK = finish("Pit lane", "FF2F78", .08, .22, 1.9)
MINT = finish("Go mint", "4DFFB6", .08, .22, 1.9)
HOT = finish("Plasma", "FFF4C8", .04, .28, 2.6)
RUBBER = finish("Slick", "17192B", .04, .61)
SKIN = finish("Fan face", "FFC79A", 0, .6, .12)
SHIRT = finish("Fan shirt", "FFFFFF", 0, .6, .12)
HALF = 9.62


def truss(k, a, b, up, deep, mat, brace, n):
    """Two chords and their zigzag, both faces."""
    for z in (-deep/2, deep/2):
        for h in (0, up):
            k.rod((a[0], a[1]+h, a[2]+z), (b[0], b[1]+h, b[2]+z), .11, mat, count=8)
        for i in range(n):
            x0, x1 = (a[0]+(b[0]-a[0])*t/n for t in (i, i+1))
            lo, hi = (0, up) if i % 2 else (up, 0)
            k.rod((x0, a[1]+lo, a[2]+z), (x1, a[1]+hi, a[2]+z), .06, brace, count=6)


def start_gantry():
    k = Model()
    for s in SIDES:
        x = s*(HALF+.55)
        k.box((x, .5, 0), (1.7, 1.4, 1.9), INK, .16)
        k.box((x, 1.24, 0), (1.5, .12, 1.7), GOLD, .05)
        for dx in SIDES:
            for dz in SIDES:
                k.rod((x+dx*.42, 1.2, dz*.5), (x+dx*.34, 8.7, dz*.42), .1, SLATE, count=8)
        for i in range(7):
            y = 1.7+i
            for dz in SIDES:
                f = 1 if i % 2 else -1
                k.rod((x-f*.4, y, dz*.47), (x+f*.38, y+.95, dz*.45), .05, AQUA if i % 2 else SUN, count=6)
        k.box((x, 8.9, 0), (1.35, .5, 1.35), NAVY, .1)
        # A star on each tower.
        star = [(cos(pi/2+i*pi/5)*(1.05 if i % 2 == 0 else .48), sin(pi/2+i*pi/5)*(1.05 if i % 2 == 0 else .48)) for i in range(10)]
        k.prism((x, 10.3, 0), star, .34, GOLD, X, Y, .06)
        k.rod((x, 9.1, 0), (x, 9.7, 0), .09, SLATE)
    truss(k, (-HALF, 6.35, 0), (HALF, 6.35, 0), 2.3, 1.05, SLATE, NAVY, 16)
    k.box((0, 7.5, .62), (13.4, 1.86, .24), INK, .1)
    k.box((0, 8.5, .62), (13.7, .13, .34), PINK, .03)
    k.box((0, 6.5, .62), (13.7, .13, .34), AQUA, .03)
    k.text("START / FINISH", (0, 7.52, .76), 1.02, MILK, 7.6)
    for s in SIDES:
        for i in range(6):
            for j in range(4):
                k.box((s*(4.42+i*.42), 6.87+j*.42, .75), (.41, .41, .05), MILK if (i+j) % 2 else INK, 0)
    # The light bar hangs under the truss. The five lenses are separate pieces.
    k.box((0, 5.55, .3), (7.3, 1.25, .5), INK, .16)
    k.box((0, 6.24, .3), (7.5, .1, .62), GOLD, .03)
    for i in range(4):
        x = (i-1.5)*1.7
        k.turn((x, 5.52, .5), [(.62, 0), (.62, .3), (.55, .34), (.52, .05)], SLATE, Z, 24)
    for s in SIDES:
        k.rod((s*3.2, 6.1, .3), (s*3.2, 6.6, .1), .08, SLATE)
    return k


def start_lamp():
    k = Model()
    k.turn((0, 0, 0), [(0, .2), (.2, .18), (.38, .11), (.5, 0), (.5, -.03), (0, -.03)], HOT, Z, 28)
    return k


def stand():
    """Twelve metres of seats on four steps, under a wing roof. Faces -X of the
    road's right side: the road runs along Z at x < 0."""
    k = Model()
    w = 12.0
    for i in range(4):
        x, y = .9+i*1.25, .75+i*.72
        k.box((x, y/2-.6, 0), (1.27, y+1.2, w), NAVY if i % 2 else INK, .04)
        k.box((x-.6, y+.02, 0), (.09, .08, w-.1), AQUA if i % 2 == 0 else PINK, .02)
        for j in range(12):
            z = (j-5.5)*.98
            k.box((x+.25, y+.24, z), (.55, .12, .78), TEAL if (i+j) % 3 else SUN, .05)
            k.box((x+.52, y+.55, z), (.1, .56, .78), TEAL if (i+j) % 3 else SUN, .04)
    k.box((.12, .55, 0), (.16, .95, w), INK, .04)
    k.box((.02, .62, 0), (.05, .5, w-.5), RED, .02)
    for i in range(6):
        k.box((-.02, .62, (i-2.5)*1.9), (.04, .34, .95), MILK, .02)
    for z in (-w/2+.3, w/2-.3):
        k.rod((5.75, -.6, z), (5.6, 6.3, z), .15, SLATE)
        k.tube([(5.6, 6.2, z), (3.4, 6.75, z), (.6, 6.55, z), (-.7, 6.0, z)], [.13, .12, .1, .07], SLATE)
    k.loft([[(5.9, 6.32, z), (3.3, 6.95, z), (.4, 6.72, z), (-1.0, 6.08, z), (-1.0, 6.2, z), (.4, 6.88, z),
             (3.3, 7.12, z), (5.9, 6.5, z)] for z in (-w/2, w/2)], MILK)
    for z in range(-5, 6):
        k.loft([[(5.9, 6.52, z-.2), (3.3, 7.14, z-.2), (.4, 6.9, z-.2), (-1.0, 6.22, z-.2)],
                [(5.9, 6.52, z+.2), (3.3, 7.14, z+.2), (.4, 6.9, z+.2), (-1.0, 6.22, z+.2)]], RED if z % 2 else SUN, caps=False)
    k.rod((-1.0, 6.12, -w/2), (-1.0, 6.12, w/2), .09, HOT)
    return k


def fan():
    """One of the crowd: arms up, a round head and a cap. White shirt, tinted in the game."""
    k = Model()
    k.turn((0, 0, 0), [(0, 0), (.22, 0), (.27, .25), (.24, .62), (.13, .78), (0, .8)], SHIRT, Y, 10)
    k.oval((0, .99, 0), (.17, .19, .17), SKIN, 10, 6)
    k.turn((0, 1.04, 0), [(.185, 0), (.17, .1), (.08, .17), (0, .18)], SHIRT, Y, 10)
    for s in SIDES:
        k.rod((s*.2, .62, 0), (s*.4, 1.18, -.04), .065, SHIRT, count=6)
        k.oval((s*.42, 1.24, -.05), (.08, .09, .08), SKIN, 6, 4)
    return k


def arrow_board():
    """Three chevrons to the right. Turned round for a left-hand bend."""
    k = Model()
    for x in (-1.9, 1.9):
        k.rod((x, -.5, -.05), (x, 1.2, -.05), .09, SLATE)
    k.box((0, 1.75, 0), (5.2, 1.75, .22), INK, .12)
    k.box((0, 2.66, 0), (5.3, .1, .3), PINK, .03)
    k.box((0, .84, 0), (5.3, .1, .3), PINK, .03)
    for i in range(3):
        x = (i-1)*1.55
        k.prism((x, 1.75, .14), [(-.62, -.66), (-.08, -.66), (.55, 0), (-.08, .66), (-.62, .66), (.02, 0)], .06, GOLD, X, Y, .015)
    return k


def can():
    k = Model()
    k.turn((0, 0, 0), [(0, -.62), (.3, -.62), (.38, -.54), (.4, -.42), (.4, .42), (.38, .54), (.3, .62), (0, .62)], AQUA, Y, 24)
    for y in (-.5, .5):
        k.ring((0, y, 0), .4, .05, GOLD, Y, 24)
    k.disk((0, .66, 0), .24, .08, MILK, Y, 18)
    star = [(cos(pi/2+i*pi/5)*(.36 if i % 2 == 0 else .16), sin(pi/2+i*pi/5)*(.36 if i % 2 == 0 else .16)) for i in range(10)]
    for s in SIDES:
        k.prism((0, 0, s*.4), star, .1, HOT, X*s, Y, .02)
    return k


def tyres():
    k = Model()
    for i in range(3):
        for j in range(4):
            z = (j-1.5)*1.02
            paint = [RED, MILK][(i+j) % 2]
            k.turn((0, .2+i*.4, z), [(.24, -.19), (.44, -.19), (.5, -.12), (.5, .12), (.44, .19), (.24, .19)], RUBBER, Y, 14, True)
            k.ring((0, .2+i*.4, z), .5, .045, paint, Y, 14)
    return k


def mast():
    """A lamp mast beside the road, reaching over it."""
    k = Model()
    k.box((0, .1, 0), (.8, 1.0, .8), INK, .1)
    k.tube([(0, .5, 0), (.05, 3.2, 0), (-.1, 5.6, 0), (-.9, 7.1, 0), (-2.4, 7.7, 0)], [.17, .15, .13, .11, .09], SLATE)
    k.rod((-.3, 6.15, 0), (-2.2, 6.9, 0), .05, SUN)
    k.box((-3.2, 7.68, 0), (1.9, .2, .62), INK, .08)
    k.box((-3.2, 7.55, 0), (1.66, .07, .46), HOT, .03)
    for y in (1.3, 1.7, 2.1):
        k.ring((.02, y, 0), .21, .05, AQUA, Y, 16)
    return k


def speaker():
    k = Model()
    k.box((0, .4, 0), (2.5, 1.7, 1.9), INK, .14)
    for i in range(3):
        y = 2.2+i*1.9
        k.box((0, y, 0), (2.2, 1.8, 1.7), NAVY if i % 2 else INK, .12)
        for r, m in ((.74, SLATE), (.6, INK), (.44, PINK if i % 2 else AQUA), (.32, INK), (.14, GOLD)):
            k.disk((0, y, .86+(.74-r)*.12), r, .1, m, Z, 26)
    k.box((0, 7.1, 0), (2.4, .16, 1.9), GOLD, .05)
    return k


def hoop():
    """The arch over the launch on the crown of the roof."""
    k = Model()
    for s in SIDES:
        k.box((s*(HALF+.2), .3, 0), (1.3, 1.4, 1.5), INK, .14)
    n = 22
    for r, m, t in ((HALF+.2, NAVY, .36), (HALF-.14, GOLD, .08), (HALF+.56, PINK, .09)):
        k.tube([(cos(pi*i/n)*r, .6+sin(pi*i/n)*r*.78, 0) for i in range(n+1)], [t]*(n+1), m)
    for i in range(1, n):
        a = pi*i/n
        r = HALF+.2
        k.disk((cos(a)*r, .6+sin(a)*r*.78, .38), .17, .1, HOT if i % 2 else AQUA, Z, 12)
    k.box((0, 8.75, .2), (6.2, 1.5, .4), INK, .16)
    k.box((0, 9.56, .2), (6.4, .12, .52), GOLD, .03)
    k.box((0, 7.94, .2), (6.4, .12, .52), GOLD, .03)
    k.text("FLY!", (0, 8.76, .44), 1.05, HOT, 5.0)
    return k


def blimp():
    k = Model()
    k.turn((0, 0, 0), [(0, -9), (.9, -8.6), (2.2, -6.8), (3.0, -3.6), (3.2, 0), (2.9, 3.6), (2.0, 6.6), (.9, 8.4), (0, 8.8)], MILK, Z, 32, True)
    for z in (-4.6, 0, 4.4):
        k.ring((0, 0, z), 3.2 if z == 0 else 2.8, .12, SUN, Z, 32)
    for i in range(4):
        a = pi/4+i*pi/2
        u = X*cos(a)+Y*sin(a)
        k.prism(u*2.1+Z*7.2, [(-1.1, -1.4), (1.5, -1.0), (1.7, 1.3), (-1.1, 1.0)], .2, PINK, u, Z, .04)
    k.box((0, -3.5, -.6), (1.5, 1.1, 3.4), NAVY, .3)
    k.box((0, -3.4, -.6), (1.56, .34, 2.9), HOT, .06)
    return k


def grid_box():
    """The painted place of one kart on the grid."""
    k = Model()
    k.box((0, .012, -1.9), (2.9, .02, .22), MILK, 0)
    for s in SIDES:
        k.box((s*1.36, .012, -1.2), (.18, .02, 1.5), MILK, 0)
    return k


MODELS = {"StartGantry": start_gantry, "StartLamp": start_lamp, "Stand": stand, "Fan": fan, "ArrowBoard": arrow_board,
          "Can": can, "Tyres": tyres, "Mast": mast, "Speaker": speaker, "Hoop": hoop, "Blimp": blimp, "GridBox": grid_box}


def proof(folder):
    bpy.ops.import_scene.gltf(filepath=str(OUT / "neon_circuit.glb"))
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 6
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1500, 820
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.05, .05, .15, 1)
    places = {"StartGantry": (0, 0, 0), "StartLamp": (1.7, 5.52, .52), "Stand": (13, 0, 6), "Fan": (3.5, 0, 9), "ArrowBoard": (-6, 0, 8),
              "Can": (0, 1, 9), "Tyres": (-10, 0, 9), "Mast": (-13, 0, 4), "Speaker": (-17, 0, 2), "Hoop": (0, 0, -14),
              "Blimp": (-4, 17, -20), "GridBox": (1.5, 0, 6)}
    for name, at in places.items():
        next(o for o in scene.objects if o.name == name).location = point(at)
    for where, color, energy, size in [((-6, 14, 16), (.7, .85, 1), 3500, 8), ((14, 8, 14), (1, .6, .6), 2200, 6)]:
        bpy.ops.object.light_add(type='AREA', location=point(where))
        key = bpy.context.object
        key.data.color, key.data.energy, key.data.size = color, energy, size
        key.rotation_euler = (-key.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.camera_add(location=point((2, 6.5, 27)))
    cam = scene.camera = bpy.context.object
    from mathutils import Vector
    cam.rotation_euler = (Vector(point((0, 5.4, 0)))-cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 26
    scene.render.filepath = str(Path(folder) / "kit.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    kit.OUTPUT = OUT
    kit.export("neon_circuit", {name: make() for name, make in MODELS.items()})
    for arg in sys.argv:
        if arg.startswith("--proof="):
            proof(arg.partition("=")[2])
