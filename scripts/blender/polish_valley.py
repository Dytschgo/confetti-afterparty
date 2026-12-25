"""Core pedestal, bridge parapet, flower hedge and paper outfall for Confetti Works.
blender -b --factory-startup --python-exit-code 1 -P scripts/blender/polish_valley.py [-- name ...]
Godot metres, Y up. Palette and helpers come from the original Works exporter.
"""
import sys
from math import cos, sin, pi, tau, copysign
from pathlib import Path

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import confetti_works as works
from confetti_works import V, X, Y, Z, SIDES, finish, hoop, oval, pipe, radial, solid
from prop_mesh import active, beam, box, cylinder, lathe, material, tube_ring

OUT = Path(__file__).resolve().parents[2] / "assets/props/rebuild"


def turned(name, center, axis, outline, mat, segments=48, edge=.014):
    """Lathe a closed counterclockwise (radius, depth) outline with crisp chamfered corners."""
    profile = []
    pts = [V((r, d, 0)) for r, d in outline]
    for i, p in enumerate(pts):
        for q in (pts[i - 1], pts[(i + 1) % len(pts)]):
            way = q - p
            profile.append(tuple((p + way.normalized() * min(edge, way.length * .3))[:2]))
    obj = lathe(name, center, axis, profile, mat, segments)
    active(obj)
    bpy.ops.object.shade_smooth_by_angle(angle=.7)
    return obj


def core():
    glass = material("Charge glow", "ff5729", 0, .3, 1.5)
    ivory = material("Needle ivory", "fff0bc", 0, .4, .45)
    tip = material("Needle tip", "ff3434", 0, .4, .9)
    lit = material("Lit tumbler", "ffb637", .1, .3, 1.1)
    turned("Plinth", (0, 0, 0), Y, [(.6, .03), (1.31, .03), (1.31, .14), (1.23, .19), (1.23, .25),
           (1.16, .31), (.6, .31)], works.brass)
    lathe("Boiler", (0, 0, 0), Y, [(.6, .28), (1.05, .28), (1.05, .33), (1.085, .48), (1.105, .7), (1.11, .87),
          (1.105, 1.04), (1.085, 1.26), (1.05, 1.41), (1.05, 1.5), (.6, 1.5)], works.iron, 48)
    turned("Girth band", (0, 0, 0), Y, [(1.0, .82), (1.145, .82), (1.145, .94), (1.0, .94)], works.bronze)
    for i in range(24):
        d = X * sin(tau * (i + .5) / 24) + Z * cos(tau * (i + .5) / 24)
        oval(d * 1.145 + Y * .88, [.027] * 3, works.gold, 8)
    # Vertical lap straps on the boiler, clear of the hatch and the gauge pipes in front.
    for i in range(2, 9):
        a = tau * i / 10
        d = X * sin(a) + Z * cos(a)
        pipe([d * (r + .012) + Y * y for r, y in ((1.05, .31), (1.085, .48), (1.11, .87), (1.085, 1.26), (1.05, 1.43))],
             .036, works.brass, 8)
    turned("Socket rim", (0, 0, 0), Y, [(.76, 1.40), (1.17, 1.40), (1.28, 1.49), (1.28, 1.60), (1.19, 1.68),
           (.93, 1.72), (.76, 1.72)], works.brass)
    tube_ring("Rim bead", (0, 1.69, 0), Y, 1.05, .03, works.gold, 48)
    dome = [(.84 * cos(t), 1.66 + .32 * sin(t)) for t in (j * pi / 16 for j in range(8))]
    lathe("Charge", (0, 0, 0), Y, [(.03, 1.62), (.84, 1.62)] + dome + [(.03, 1.98)], glass, 32)
    for i in range(8):
        a = tau * (i + .5) / 8
        d = X * sin(a) + Z * cos(a)
        pipe([d * (.90 * cos(t)) + Y * (1.68 + .35 * sin(t)) for t in (j * pi / 14 for j in range(7))],
             .026, works.gold, 6)
    turned("Cage cap", (0, 0, 0), Y, [(.02, 1.95), (.24, 1.95), (.24, 2.03), (.17, 2.08), (.02, 2.08)], works.brass, 24)

    # Gauge. The dial face stays 0.16 in front of the pivot, below the code-set ticks.
    p = V((0, 1.63, 1.25))
    turned("Housing", p, Z, [(.02, -.30), (.38, -.30), (.55, -.18), (.60, -.04), (.60, .06), (.02, .06)], works.iron)
    turned("Bezel", p, Z, [(.58, -.04), (.655, .01), (.655, .19), (.615, .245), (.565, .245), (.532, .20),
           (.532, .03)], works.brass)
    cylinder("Dial face", p + Z * .10, Z, .54, .12, works.ink, 48, False)
    tube_ring("Dial border", p + Z * .163, Z, .522, .010, works.gold, 48)
    for i in range(8):
        cylinder("Bezel screw", p + radial(tau * (i + .5) / 8) * .592 + Z * .246, Z, .021, .02, works.bronze, 8, False)
    for i in range(16):
        d = radial(tau * i / 16)
        beam("Dial ray", p + d * .06 + Z * .162, p + d * (.19 if i % 2 else .145) + Z * .162, .014, .008, works.bronze)
    cylinder("Arbor", p + Z * .17, Z, .055, .03, works.brass, 20)
    for j in range(3):
        q = p + V(((j - 1) * .24, -.27, .163))
        tube_ring("Tumbler seat", q, Z, .054, .009, works.brass, 24)
    for s in SIDES:
        pipe([(s * .36, 1.20, 1.21), (s * .36, 1.06, 1.21), (s * .36, .74, 1.205), (s * .36, .64, 1.17),
              (s * .36, .59, 1.09), (s * .36, .58, .96)], .037, works.brass, 10)
        cylinder("Wall flange", (s * .36, .58, 1.055), (s * .33, 0, 1), .075, .05, works.bronze, 16)
        cylinder("Union", (s * .36, 1.0, 1.21), Y, .058, .07, works.bronze, 10)
    q = V((0, .57, 1.075))
    turned("Hatch", q, Z, [(.02, -.08), (.215, -.08), (.215, .04), (.185, .07), (.135, .07), (.12, .045),
           (.02, .045)], works.brass, 32)
    cylinder("Hatch glow", q + Z * .045, Z, .125, .03, glass, 24, False)
    for dy in (-.06, 0, .06):
        beam("Grille", q + V((-.12, dy, .066)), q + V((.12, dy, .066)), .018, .02, works.brass)
    for i in range(6):
        oval(q + radial(tau * i / 6) * .175 + Z * .068, (.016, .016, .013), works.gold, 8)
    finish("Pedestal")

    solid("Spear", [(x, y, 0) for x, y in
          ((-.017, -.11), (.017, -.11), (.027, 0), (.014, .40), (-.014, .40), (-.027, 0))], .024, ivory, .004)
    oval((0, .45, 0), (.042, .042, .024), tip, 12)
    turned("Hub", (0, 0, 0), Z, [(.004, -.05), (.058, -.05), (.058, .012), (.035, .032), (.004, .032)], works.gold, 24, .006)
    finish("Needle")
    oval((0, 0, 0), (.046, .046, .040), lit, 14)
    finish("Tumbler")
    box("Tick", (0, 0, 0), (1, 1, 1), works.gold, .24)
    finish("Tick")

    # Two turns of twisted match cord on the floor, led up over the plinth.
    braid = material("Burning braid", "ffb637", 0, .6, .8)
    path = []
    for i in range(145):
        t = i / 144
        a = 2.12 * tau * t + .6
        r = 1.95 - .34 * min(1, t / .94)
        y = .115
        if t > .94:
            k = (t - .94) / .06
            r -= .47 * k
            y += .13 * sin(k * pi / 2)
        path.append(V((r * cos(a), y, r * sin(a))))
    for s, mat in ((0, braid), (pi, works.bronze)):
        cord = []
        for i, q in enumerate(path):
            out = V((q.x, 0, q.z)).normalized()
            cord.append(q + (out * cos(i * 1.05 + s) + Y * sin(i * 1.05 + s)) * .028)
        pipe(cord, .033, mat, 6)
    # Sparking clips sit on the cord itself.
    for i in range(3, 134, 8):
        way = (path[i + 1] - path[i - 1]).normalized()
        cylinder("Clip", path[i], way, .072, .07, works.brass, 14)
        oval(path[i] + Y * .085, [.055] * 3, lit, 10)
    finish("FuseCoil")


def parapet():
    shaft = material("Bridge limestone", "a99389", 0, .76)
    dressed = material("Bridge capstone", "d9b48d", 0, .74)
    box("Foot", (0, .09, 0), (.42, .18, .50), dressed, .025)
    box("Shaft", (0, .54, 0), (.33, .80, .36), shaft, .022)
    for s in SIDES:
        box("Panel", (s * .165, .54, 0), (.03, .50, .22), dressed, .012)
        box("Panel", (0, .54, s * .18), (.20, .50, .03), dressed, .012)
    box("Neck", (0, .925, 0), (.39, .07, .42), dressed, .02)
    box("Cap", (0, 1.005, 0), (.47, .10, .50), dressed, .034)
    turned("Finial", (0, 0, 0), Y, [(.01, 1.04), (.12, 1.04), (.12, 1.075), (.07, 1.10), (.01, 1.10)], works.brass, 16, .008)
    oval((0, 1.12, 0), (.075, .06, .075), works.brass, 12)
    finish("Post")

    box("Sill", (0, .11, 0), (.31, .14, 1.70), dressed, .025)
    for j in range(5):
        lathe("Baluster", (0, 0, (j - 2) * .30), Y, [(.02, .17), (.085, .17), (.085, .22), (.05, .245), (.054, .28),
              (.092, .37), (.086, .45), (.050, .60), (.046, .665), (.078, .69), (.078, .74), (.02, .74)], shaft, 12)
    box("Top course", (0, .775, 0), (.25, .08, 1.70), dressed, .022)
    lathe("Handrail", (0, .872, 0), Z, [(.01, -.86)] + [(.066, z) for z in (-.86, .86)] + [(.01, .86)], works.brass, 14)
    for z in (-.6, 0, .6):
        box("Saddle", (0, .825, z), (.10, .05, .09), works.brass, .012)
    for s in SIDES:
        turned("Ferrule", (0, .872, s * .80), Z, [(.03, -.05), (.092, -.05), (.092, .05), (.03, .05)], works.brass, 14, .012)
    finish("Span")


def hedge():
    leaves = ["14513d", "1e6345", "2f7a49", "46923f", "6fae48"]
    petals = ["ff285b", "ffc21b", "39eaf2", "ce31ff", "ff702c", "ff5ebc", "fff0c8"]
    half = 1.13

    def surface(u, w):
        # Clipped box-section hedge with softly rounded shoulders and ends.
        z = half * w
        pinch = (1 - abs(w) ** 7) ** .32 if abs(w) < 1 else 0
        c, s = cos(u), sin(u)
        x = copysign(abs(c) ** .52, c) * .62 * (.62 + .38 * pinch)
        return V((x, .03 + abs(s) ** .55 * .50 * (.55 + .45 * pinch), z))

    for name, seed in (("HedgeA", 712), ("HedgeB", 727), ("HedgeC", 741)):
        plant = works.Painted(seed)
        rng = plant.rng
        rows, cols = 10, 12
        grid = [[surface(pi * i / cols, 2 * j / rows - 1) for i in range(cols + 1)] for j in range(rows + 1)]
        for j in range(rows):
            for i in range(cols):
                plant.face([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]][::-1], leaves[0])
        for j in (0, rows):
            fan = grid[j] if j else grid[j][::-1]
            plant.face(fan[::-1], leaves[0])

        def frame(u, w):
            p = surface(u, w)
            n = (surface(u + .02, w) - surface(u - .02, w)).cross(surface(u, w + .01) - surface(u, w - .01)).normalized()
            n = n if n.dot(p - V((0, .2, p.z))) > 0 else -n
            return p, n

        def facing(points, n, color):
            if (points[1] - points[0]).cross(points[2] - points[0]).dot(n) < 0:
                points = points[::-1]
            plant.face(points, color)

        def leaf(p, n, way, length, width, color, lift=.4):
            side = n.cross(way).normalized() * width
            mid = p + way * length * .45 + n * length * lift * .55
            tip = p + way * length + n * length * lift * .5
            for s in SIDES:
                points = [p, mid + side * s - n * width * .35, tip]
                facing([V((q.x, max(q.y, .01), q.z)) for q in points], n, color)
        for i in range(480):
            # Even spacing over arc length and run, denser toward the crown.
            u = pi * ((i * .61803) % 1)
            w = -0.985 + 1.97 * (i + rng.random()) / 480
            p, n = frame(u, w)
            way = V((rng.uniform(-1, 1), rng.uniform(-.2, 1), rng.uniform(-1, 1)))
            way = (way - n * way.dot(n)).normalized()
            tone = 1 + min(3, max(0, int(n.y * 1.9 + rng.uniform(-.1, 1.5))))
            leaf(p + n * .004, n, way, rng.uniform(.13, .19), rng.uniform(.042, .058), leaves[tone])
        # Folded paper blooms sit on the clipped face.
        spots = []
        while len(spots) < 15:
            u, w = rng.uniform(.13, .87) * pi, rng.uniform(-.88, .88)
            p, n = frame(u, w)
            if all((p - q).length > .27 for q in spots):
                spots.append(p)
                n = (n + Y * .35).normalized()
                a = n.orthogonal().normalized()
                b = n.cross(a)
                q = p + n * .045
                color = petals[(len(spots) + seed) % 7]
                size = rng.uniform(.105, .135)
                turn = rng.random() * tau
                for k in range(5):
                    t = turn + tau * k / 5
                    leaf(q, n, a * cos(t) + b * sin(t), size, size * .43, color, .5)
                ring = [q + (a * cos(turn + tau * k / 5) + b * sin(turn + tau * k / 5)) * size * .30 + n * .035 for k in range(5)]
                for k in range(5):
                    facing([ring[k - 1], q + n * .072, ring[k]], n, "ffd84a" if color != "ffc21b" else "ff702c")
        plant.draw(name)
        finish(name)


def outfall():
    """Origin at the lip. The hall wall is at z -1.73 and its roof slab at y -0.12."""
    enamel = material("Outfall enamel", "007d83", .2, .3)
    turned("Flange", (0, 0, 0), Z, [(1.68, -.34), (2.14, -.34), (2.14, -.08), (2.07, -.02), (1.70, -.02)], works.brass, 56, .02)
    tube_ring("Mouth bead", (0, 0, -.03), Z, 1.71, .062, works.gold, 56, 8)
    tube_ring("Outer bead", (0, 0, -.21), Z, 2.13, .045, works.gold, 56)
    for i in range(16):
        cylinder("Flange bolt", radial(tau * (i + .5) / 16) * 1.93 + Z * .015, Z, .068, .09, works.ink, 6)
    turned("Barrel", (0, 0, 0), Z, [(1.40, -1.90), (1.52, -1.90), (1.52, -1.02), (1.95, -.46), (1.95, -.30), (1.80, -.30)],
           enamel, 48, .05)
    for z in (-1.12, -1.80):
        turned("Barrel band", (0, 0, z), Z, [(1.48, -.075), (1.60, -.075), (1.60, .075), (1.48, .075)], works.gold, 48, .02)
    # A real recess: tapering dark liner, two expansion rings and a far end.
    turned("Throat", (0, 0, 0), Z, [(1.16, -1.62), (1.24, -1.62), (1.76, -.30), (1.76, -.06), (1.69, -.06), (1.66, -.30)],
           works.ink, 48, .01)
    cylinder("Far end", (0, 0, -1.60), Z, 1.22, .06, works.ink, 40, False)
    for r, z in ((1.555, -.55), (1.355, -1.06)):
        tube_ring("Expansion ring", (0, 0, z), Z, r, .045, works.bronze, 48)
    # The lower half is closed by a fan weir. Paper leaves over its rolled lip.
    turn = [pi + .062 + (pi - .124) * i / 28 for i in range(29)]
    solid("Weir", [(1.70 * cos(a), 1.70 * sin(a), -.16) for a in turn], .09, enamel)
    for i in range(1, 8):
        d = radial(pi + pi * i / 8)
        beam("Weir rib", d * .42 + V((0, -.10, -.105)), d * 1.66 + Z * -.105, .075, .05, works.gold)
    solid("Weir boss", [(.42 * cos(a), .42 * sin(a) - .1, -.10) for a in turn], .07, works.brass, .01)
    pipe([(-1.68, -.11, -.10), (1.68, -.11, -.10)], .072, works.gold, 10)
    box("Tray", (0, -.16, -.74), (2.55, .06, 1.2), works.brass, .01)
    # Elbow down through the roof, ending inside the cornice slab.
    pipe([(0, 0, -1.4)] + [(0, cos(a) - 1, -1.5 - sin(a)) for a in (j * pi / 20 for j in range(11))], .98, works.brass, 32)
    turned("Roof collar", (0, -.12, -2.5), Y, [(.9, -.04), (1.26, -.04), (1.26, .06), (1.10, .16), (.9, .16)], works.bronze, 40, .02)
    tube_ring("Elbow seam", (0, cos(pi / 4) - 1, -1.5 - sin(pi / 4)), (0, -1, -1), .98, .055, works.gold, 40)
    for s in SIDES:
        web = [(.58, -.10), (1.62, -.10), (1.56, .08), (1.18, .20), (.86, .46), (.66, .86), (.58, 1.02), (.36, 1.02), (.36, .30)]
        obj = solid("Bracket", [(z, y, 0) for z, y in web], .17, works.bronze, .02)
        for v in obj.data.vertices:
            # Blender axes: x right, y backward, z up. Swing the profile from X into the depth axis.
            v.co = (s * 1.84 + v.co.y, v.co.x, v.co.z)
        obj.data.update()
        active(obj)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        box("Bracket foot", (s * 1.84, -.09, -1.14), (.42, .09, 1.0), works.brass, .02)
        for z in (-.78, -1.5):
            for dx in (-.145, .145):
                cylinder("Anchor bolt", (s * 1.84 + dx, -.035, z), Y, .042, .07, works.ink, 6, False)
    finish("Outfall")


BUILDERS = {"valley_core_pedestal": core, "valley_parapet": parapet, "valley_hedge": hedge, "valley_outfall": outfall}

if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
    for name in wanted:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        works.palette()
        BUILDERS[name]()
        path = OUT / (name + ".glb")
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_normals=True,
                                  export_texcoords=False, export_vertex_color="ACTIVE", export_animations=False)
        for obj in bpy.context.scene.objects:
            assert not obj.data.validate(), obj.name
            obj.data.calc_loop_triangles()
            print("VERIFIED", name, obj.name, len(obj.data.loop_triangles), "triangles",
                  len(obj.data.materials), "materials", flush=True)
