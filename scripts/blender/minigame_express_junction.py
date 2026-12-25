"""Clocktower Junction. Blender 5.3 --background --python this_file [-- --render].

All construction is in Godot metres, Y up, Z towards the dispatcher. The
tabletop is at .90, sleepers end at .945 and the rail crowns are at 1.00.
Meshes are batched by moving part, with their origin at the bearing centre.
"""
import json
from math import atan2, cos, pi, sin, tau
from pathlib import Path
import random
import re
import struct
import sys
import tempfile

import bpy
import bmesh
from mathutils import Vector as V

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/minigames/express_junction.glb"
VIEW = (ROOT / "game/scale/activities/express/stage_junction.gd").read_text(encoding="utf-8")
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(101)
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
SIDES = (-1, 1)


def xyz(p):
    return V((p[0], -p[2], p[1]))


def mat(name, rgb, metal=0.08, rough=0.46, glow=0):
    col = tuple(((v / 255 + 0.055) / 1.055) ** 2.4 for v in bytes.fromhex(rgb)) + (1,)
    m = bpy.data.materials.new(name)
    m.diffuse_color = col
    shader = m.node_tree.nodes["Principled BSDF"]
    for key, value in [("Base Color", col), ("Metallic", metal), ("Roughness", rough),
                       ("Emission Color", col), ("Emission Strength", glow)]:
        shader.inputs[key].default_value = value
    return m


gold = mat("Champagne filigree", "ffcd70", .67, .25)
brass = mat("Antique brass", "bf7839", .61, .31)
steel = mat("Nickel silver", "c7dbea", .68, .26)
iron = mat("Blued steel", "23324a", .47, .32)
black = mat("Carbon", "101527")
wood = mat("French polished mahogany", "783229", .14, .30)
walnut = mat("Walnut burl", "42202a")
oak = mat("Oiled sleepers", "90523a")
pine = mat("Fir", "125047")
felt = mat("Billiard green", "164844", .01, .85)
jade = mat("Malachite enamel", "087f77", .26, .25)
ruby = mat("Cardinal lacquer", "d12d43", .26, .25)
blue = mat("Midnight blue", "284880", .23, .30)
amber = mat("Marigold enamel", "ef8f32", .25, .27)
porcelain = mat("Warm porcelain", "ffebbc")
light = mat("Tungsten", "ffd276", .06, .3, 1.5)
mint = mat("Verdigris glass", "4bf6ba", .04, .25, .8)
red = mat("Ruby glass", "ff354b", .05, .23, .7)
stone = mat("Alpine granite", "657790")
slate = mat("Blue slate", "394866")
frost = mat("Glacial blue", "95bdd6")
snow = mat("Snow", "e4f6ff", .01, .73)
lake = mat("Frozen lake", "2793a3", .21, .22)


class Part:
    def __init__(self, title, at=(0, 0, 0), parent=None):
        self.title, self.at, self.parent = title, at, parent
        self.verts, self.faces, self.finishes, self.ids = [], [], [], []

    def add(self, points, faces, finish):
        if finish not in self.finishes:
            self.finishes.append(finish)
        slot = self.finishes.index(finish)
        start = len(self.verts)
        self.verts.extend(map(xyz, points))
        for face in faces:
            self.faces.append(tuple(start + i for i in face))
            self.ids.append(slot)

    def loft(self, loops, finish):
        """Bridge matching section rings and cap the two ends."""
        n, last = len(loops[0]), len(loops) - 1
        faces = [tuple(reversed(range(n))), tuple(range(last*n, last*n+n))]
        for j in range(last):
            for i in range(n):
                a, b = j*n+i, j*n+(i+1) % n
                faces.append((a, b, b+n, a+n))
        self.add([p for row in loops for p in row], faces, finish)

    def box(self, c, size, finish, bevel=0, x=X, y=Y):
        a, b, d = (l*.5 for l in size)
        w = min(bevel, a*.8, b*.8, d*.8)
        z = x.cross(y)
        loops = []
        for h, inset in ([(-b, w*.75), (-b+w, 0), (b-w, 0), (b, w*.75)] if w else [(-b, 0), (b, 0)]):
            ax, dz = a-inset, d-inset
            k = w-inset
            ring = [(-ax+k, -dz), (ax-k, -dz), (ax, -dz+k), (ax, dz-k),
                    (ax-k, dz), (-ax+k, dz), (-ax, dz-k), (-ax, -dz+k)]
            loops.append([V(c)+x*u+y*h+z*v for u, v in (ring if w else ring[::2])])
        self.loft(loops, finish)

    def turn(self, c, axis, profile, finish, n=16):
        axis = axis.normalized()
        a = axis.orthogonal().normalized()
        b = axis.cross(a)
        ring = [a*cos(tau*i/n) + b*sin(tau*i/n) for i in range(n)]
        self.loft([[V(c)+h*axis+r*p for p in ring] for h, r in profile], finish)

    def disk(self, c, axis, r, depth, finish, n=16):
        self.turn(c, axis, [(-depth/2, r), (depth/2, r)], finish, n)

    def beam(self, start, end, r, finish, n=8):
        a, b = V(start), V(end)
        self.disk((a+b)*.5, b-a, r, (b-a).length, finish, n)

    def ball(self, c, r, finish, n=12):
        self.turn(c, Y, [(r*sin(t), r*cos(t)) for t in (-1.39, -1.0, -.52, 0, .52, 1.0, 1.39)], finish, n)

    def prism(self, outline, z, depth, finish):
        self.loft([[(x, y, z+dz) for x, y in outline] for dz in (-depth*.5, depth*.5)], finish)

    def finish(self):
        mesh = bpy.data.meshes.new(self.title)
        mesh.from_pydata(self.verts, [], self.faces)
        for m in self.finishes:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", self.ids)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(self.title, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = xyz(self.at)
        obj.parent = self.parent
        return obj


def burst(p, centre, radius, count=8):
    c = V(centre)
    for i in range(count):
        d = X*cos(i*tau/count)+Z*sin(i*tau/count)
        side = d.cross(Y)
        r = radius if i % 2 == 0 else radius*.64
        p.loft([[c+Y*h+d*s+side*b for s, b in [(0, 0), (.23*r, .1*r), (r, 0), (.23*r, -.1*r)]]
                for h in (0, .008)], gold if i % 2 == 0 else brass)
    p.disk(c+Y*.01, Y, radius*.115, .018, gold)


def table():
    p = Part("JunctionTable")
    for y, width, depth, height, finish, edge in [
        (.085, 10.62, 9.10, .17, walnut, .064), (.19, 10.57, 9.06, .04, brass, .014),
        (.43, 10.44, 8.98, .44, wood, .06), (.66, 10.62, 9.13, .055, gold, .018),
        (.745, 10.72, 9.25, .12, walnut, .039), (.822, 10.76, 9.29, .042, brass, .015),
        (.863, 10.70, 9.24, .052, wood, .022), (.884, 10.14, 8.76, .032, felt, .012)]:
        p.box((0, y, -.83), (width, height, depth), finish, edge)
    for side in SIDES:
        for offset, width in [(0, .034), (.132, .013)]:
            p.box((side*(5.09+offset), .895, -.83), (width, .014, 8.79+2*offset), gold)
            p.box((0, .895, -.83+side*(4.39+offset)), (10.20+2*offset, .014, width), gold)
        for i in range(26):
            p.disk((side*5.155, .897, -5.06+i*.338), Y, .022, .022, brass, 8)
        for i in range(30):
            p.disk((-4.97+i*.343, .897, -.83+side*4.456), Y, .022, .022, brass, 8)
        for end in SIDES:
            at = V((side*5.12, 0, -.83+end*4.41))
            p.turn(at, Y, [(.02, .19), (.17, .21), (.24, .14), (.56, .14), (.65, .22), (.91, .22)], brass)
            p.disk(at+Y*.929, Y, .173, .036, jade)
            burst(p, at+Y*.947, .15)
        for x in (1.3, 3.85):
            c = V((side*x, .43, 3.671))
            p.box(c, (2.38, .345, .045), walnut, .02)
            for h in (-.141, .141):
                p.box(c+Y*h+Z*.029, (2.27, .017, .018), brass)
            for j in range(-3, 4):
                p.box(c+X*(j*.317)+Z*.03, (.113, .113, .022), gold if not j else brass, 0,
                      (X+Y).normalized(), (Y-X).normalized())
        burst(p, (side*3.89, .902, 3.035), .395, 16)
        for x in (3.28, 4.49):
            p.box((side*x, .906, 3.035), (.39, .01, .017), brass)
    p.finish()


def sample_span(name):
    data = re.search(r"const "+name+r" := \[(.*)\]", VIEW)[1]
    a, b, c, d = [V((float(x), 0, float(z))) for x, z in re.findall(r"Vector2\(([^,]+), ([^)]+)\)", data)]
    count = int(re.search(r"const SAMPLES := (\d+)", VIEW)[1])
    return [a*(1-u)**3 + b*(3*u*(1-u)**2) + c*(3*u*u*(1-u)) + d*u**3
            for u in (i/count for i in range(count+1))]


def track():
    fork, inner, outer = map(sample_span, ("FORK", "INNER", "OUTER"))
    paths = [[V((0, 0, -5.24)), fork[0]]]
    for sign, points in [(-1, fork), (1, fork), (-1, outer), (-1, inner), (1, inner), (1, outer)]:
        paths.append([V((v.x*sign, 0, v.z)) for v in points])
    rails, ties = [], Part("OakSleepers")
    # I-profile with chamfered heads. The top face at 1.000 is the wheel datum.
    section = [(-.030, .945), (.030, .945), (.030, .954), (.009, .959), (.009, .979),
               (.022, .983), (.022, .995), (.017, 1), (-.017, 1), (-.022, .995),
               (-.022, .983), (-.009, .979), (-.009, .959), (-.030, .954)]
    for k, path in enumerate(paths):
        lights = Part("RouteLights%d" % k)
        dirs = [(path[min(i+1, len(path)-1)]-path[max(i-1, 0)]).normalized() for i in range(len(path))]
        dirs[0] = Z if k < 3 else V((-.8 if k < 5 else .8, 0, 1)).normalized()
        dirs[-1] = V((-.8 if k == 1 else .8, 0, 1)).normalized() if k in (1, 2) else Z
        span = Part("RailSpan%d" % k if k else "SteelRails")
        frames = list(zip(path, dirs))
        if k >= 3:
            frames.append((path[-1]+Z*.189, Z))
        for side in SIDES:
            span.loft([[p+Y*y+Y.cross(d)*(x+side*.15) for x, y in section]
                       for p, d in frames], steel)
        rails.append(span.finish())
        lengths = [0.0]
        for a, b in zip(path, path[1:]):
            lengths.append(lengths[-1]+(b-a).length)
        total = lengths[-1]
        count = round(total/.166)
        for j in range(count):
            s = total*(j+.5)/count
            i = next(idx for idx, length in enumerate(lengths) if length >= s)
            t = (s-lengths[i-1])/(lengths[i]-lengths[i-1])
            p = path[i-1].lerp(path[i], t)
            right = Y.cross(dirs[i-1].lerp(dirs[i], t).normalized())
            # Long turnout timbers span both diverging routes.
            if not k or s > .715:
                # Skew the first few sleepers clear of the last long timber.
                if k and s < 1.1:
                    right = Y.cross(dirs[0]).lerp(right, min(1, (s-.60)*2.1)).normalized()
                ties.box(p+Y*.9225, (.493, .045, .086), oak if j%3 else wood, .007, right)
                for sign in SIDES:
                    ties.disk(p+right*(sign*.205)+Y*.95, Y, .014, .01, brass, 6)
            if (k == 0 or s > .81) and (k >= 3 or total-s > .13):
                lights.box(p+Y*.952, (.079, .014, .065), mint if k in (0, 1, 3) else iron, .006, right)
        lights.finish()
    for i, origin in enumerate([fork[0], V((-1.4, 0, -.12)), fork[-1]]):
        angle = (0, -atan2(.8, 1), atan2(.8, 1))[i]
        right = X*cos(angle)-Z*sin(angle)
        for n in range(4):
            p = origin+right.cross(Y)*(.063+n*.144)
            ties.box(p+Y*.9225, (.54+n*.124, .045, .084), oak, .006, right)
        ties.disk(origin+Y*.957, Y, .077, .024, iron)
        blade = Part("SwitchBlade%d" % i, origin+Y*.975)
        blade.disk((0, 0, 0), Y, .054, .012, brass)
        blade.disk((0, .010, 0), Y, .029, .012, gold, 10)
        blade.loft([[(x, y, z) for x, y in [(-w, -.006), (w, -.006), (w, .006), (-w, .006)]]
                    for z, w in [(0, .035), (.21, .023), (.298, .005)]], gold)
        blade.finish().rotation_euler.z = angle-.24
    for x in (-3.55, -1.15, 1.15, 3.55):
        for side in SIDES:
            sx = x+side*.15
            ties.box((sx, 1.058, 2.242), (.065, .202, .062), iron, .008)
            ties.disk((sx, 1.124, 2.19), Z, .039, .054, brass, 10)
        ties.box((x, .9225, 2.142), (.493, .045, .086), oak, .006)
        ties.box((x, 1.124, 2.24), (.43, .069, .055), ruby, .01)
        for sx in (-.068, .068):
            ties.box((x+sx, 1.124, 2.211), (.046, .067, .01), porcelain)
    # Weld the overlapping rail heads and frogs into one flush surface.
    for a, b in [(1, 2), (3, 4), (5, 6), (0, 1), (0, 3), (0, 5)]:
        bpy.context.view_layer.objects.active = rails[a]
        mod = rails[a].modifiers.new("Frog", "BOOLEAN")
        mod.operation, mod.solver, mod.object = "UNION", "MANIFOLD", rails[b]
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.data.objects.remove(rails[b], do_unlink=True)
    mesh = rails[0].data
    mesh.validate()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
    bmesh.ops.dissolve_degenerate(bm, edges=list(bm.edges), dist=1e-7)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    assert not mesh.validate() and len(mesh.vertices) > 15000
    ties.finish()



def arch(p, z, depth, rin, rout, base, n, finishes, gap=0):
    for i in range(n):
        a, b = i*pi/n+gap, (i+1)*pi/n-gap
        p.prism([(r*cos(t), base+r*sin(t)) for t, r in [(a, rin), (a, rout), (b, rout), (b, rin)]],
                z, depth, finishes[i % len(finishes)])


def portal():
    p = Part("TunnelVault")
    arch(p, -4.18, 1.92, .445, .663, 1.48, 20, [slate])
    for side in SIDES:
        p.box((side*.548, 1.19, -4.18), (.206, .58, 1.92), slate)
    p.box((0, 1.5, -5.238), (1.39, 1.2, .074), black)
    p.finish()
    for i, z in enumerate([-3.24, -4.98]):
        p = Part("Portal%d" % i)
        arch(p, z, .27, .418, .673, 1.48, 15, [stone, frost, stone, slate], .005)
        arch(p, z+.146, .035, .416, .45, 1.48, 28, [gold])
        p.prism([(-.065, 1.872), (.065, 1.872), (.103, 2.19), (-.103, 2.19)], z+.056, .236, brass)
        for side in SIDES:
            for j in range(4):
                p.box((side*.55, .9725+j*.145, z), (.262, .142, .293), stone if j%2 else frost, .009)
            p.box((side*.433, 1.19, z+.155), (.034, .58, .027), gold)
            p.box((side*.58, 1.465, z), (.36, .078, .36), brass, .014)
            for col in range(3):
                for level in range(5-col):
                    p.box((side*(.838+col*.34), 1.01+.22*level, z-.11),
                          (.335, .216, .38), slate if (col+level)%3 else stone, .014)
                p.box((side*(.838+col*.34), .94+.22*(5-col), z-.11), (.345, .08, .41), snow, .023)
            if not i:
                p.box((side*.84, 1.62, z+.118), (.176, .32, .128), brass, .022)
                p.box((side*.84, 1.62, z+.17), (.123, .23, .072), light, .022)
                p.box((side*.84, 1.62, z+.21), (.013, .23, .014), brass)
        p.finish()


def clock():
    p = Part("Clocktower")
    for y, width, height, finish in [(2.21, 1.91, .13, brass), (2.305, 1.74, .077, gold),
                                     (2.75, 1.44, .84, jade), (3.158, 1.54, .09, gold),
                                     (3.241, 1.29, .083, jade), (3.322, .94, .079, brass),
                                     (3.386, .64, .065, snow)]:
        p.box((0, y, -3.63), (width, height, .765), finish, .023)
    for sign in SIDES:
        for col in range(3):
            h = .72-col*.118
            x = sign*(.65+col*.12)
            p.box((x, 2.33+h*.5, -3.37), (.096, h, .305), brass, .016)
            p.box((x, 2.33+h*.5, -3.202), (.043, h-.12, .036), light, .01)
        p.turn((sign*.88, 2.70, -3.39), Y, [(0, .08), (.29, .061), (.46, .01)], gold, 10)
    for z, radius, depth, finish in [(-3.208, .652, .15, brass), (-3.12, .615, .055, gold),
                                      (-3.079, .565, .036, iron), (-3.055, .529, .025, porcelain),
                                      (-3.033, .336, .019, brass), (-3.017, .314, .018, jade)]:
        p.disk((0, 2.78, z), Z, radius, depth, finish, 64)
    for j in range(60):
        d = X*sin(j*tau/60)+Y*cos(j*tau/60)
        major = j % 5 == 0
        p.box(V((0, 2.78, -3.031))+d*(.44 if major else .493),
              (.042 if major else .012, .139 if major else .042, .024), iron, 0, d.cross(Z), d)
        if major:
            p.disk(V((0, 2.78, -3.003))+d*.263, Z, .015, .014, gold, 8)
    p.disk((0, 2.78, -2.935), Z, .058, .155, gold)
    p.finish()
    for title, radius, z, finish in [("HourHand", .28, -2.981, gold), ("MinuteHand", .465, -2.941, ruby)]:
        p = Part(title, (0, 2.78, z))
        p.prism([(-.021, -.085), (.021, -.085), (.038, radius*.74), (0, radius), (-.038, radius*.74)],
                0, .022, finish)
        p.finish().rotation_euler.y = -.78 if title == "HourHand" else 0
    for i, side in enumerate(SIDES):
        p = Part("Escapement%d" % i, (side*.782, 2.382, -3.074))
        p.disk((0, 0, 0), Z, .181, .062, gold, 24)
        p.disk((0, 0, .038), Z, .134, .023, iron)
        for j in range(12):
            d = X*cos(j*tau/12)+Y*sin(j*tau/12)
            p.box(d*.195, (.048, .054, .056), gold, 0, d.cross(Z), d)
            if j%2 == 0:
                p.box(d*.083+Z*.055, (.029, .124, .018), brass, 0, d.cross(Z), d)
        p.disk((0, 0, .073), Z, .047, .036, gold, 10)
        p.finish()


def landscape():
    p = Part("AlpineRange")
    trees = Part("AlpineDetail")
    for side in SIDES:
        for i, (x, z, h, r) in enumerate([(1.39, -4.41, 1.7, .83), (2.36, -4.27, 2.33, 1.03),
                                         (3.24, -4.43, 1.72, .81), (4.24, -4.31, 1.24, .8),
                                         (3.39, -3.44, 1.23, 1.02), (2.18, -3.22, 1.05, .95)]):
            c = V((side*x, .9, z))
            peak = c + Y*h + X*(side*.16)
            foot, belt, cap = [], [], []
            for j in range(12):
                a = tau*j/12
                d = (X*cos(a)+Z*sin(a)) * (r*rng.uniform(.83, 1))
                foot.append(c+d)
                belt.append(c.lerp(peak, .38)+d*.79)
                t = rng.uniform(.5, .79)
                cap.append(c.lerp(peak, t)+d*(1-t)*1.27)
            p.loft([foot, belt, cap], slate if i%2 else stone)
            p.loft([cap, [peak+(v-peak)*.065 for v in cap]], snow)
        # A single scalloped shoreline avoids overlapping coplanar caps.
        coast = []
        centre = V((side*3.57, .90, -1.39))
        for j in range(36):
            a = tau*j/36
            r = 1 + .103*cos(3*a) - .073*sin(4*a)
            coast.append((X*(side*1.18*cos(a))+Z*(.836*sin(a)+.21*cos(a)))*r)
        for scale, h, finish in [(1, .011, frost), (.931, .018, lake)]:
            p.loft([[centre+v*scale+Y*y for v in coast] for y in (.001, h)], finish)
        for j in range(12):
            x, z = rng.uniform(3.21, 3.99), rng.uniform(-1.85, -.93)
            trees.box((side*x, .923, z), (rng.uniform(.08, .31), .006, .017), frost)
        for x, z, h in [(4.69, -3.55, 1.12), (4.27, -2.64, .67), (3.94, -2.73, 1.07),
                        (2.68, -2.48, .78), (1.83, -2.51, .93), (2.19, -2.11, .64),
                        (1.4, -2.46, .55), (4.65, -.28, .96), (4.14, -.13, .69),
                        (4.44, .57, .79), (3.7, .09, .51), (2.64, 1.62, .48),
                        (2.36, 1.91, .68), (2.57, 2.2, .42), (.31, .44, .63)]:
            c = V((side*x, .90, z))
            p.disk(c+Y*.014, Y, h*.34, .026, snow, 10)
            p.disk(c+Y*(.16*h), Y, .056*h, .32*h, wood, 8)
            for j in range(3):
                b, r = (.18+j*.22)*h, (.334-j*.056)*h
                p.turn(c, Y, [(b, r), (b+.37*h, .018)], pine if j != 1 else jade, 9)
                p.turn(c, Y, [(b+.086*h, r*.842), (b+.39*h, .011)], snow, 9)
            trees.ball(c+Y*(h*1.032), .032, light, 8)
            for j in range(6):
                d = X*cos(tau*j/6)+Z*sin(tau*j/6)
                trees.ball(c+Y*(h*(.25+.22*(j%2)))+d*(h*(.26-.046*(j%2))), .026, red if j%2 else gold, 6)
    p.finish()
    trees.finish()



def signals():
    for i, (x, z) in enumerate([(.78, -1.73), (-2.23, -.32), (2.23, -.32)]):
        side = -1 if i == 1 else 1
        p = Part("SemaphoreTower%d" % i, (x, .9, z))
        p.box((0, .049, 0), (.31, .098, .285), stone, .022)
        p.turn((0, 0, 0), Y, [(.087, .138), (.132, .138), (.18, .081), (.29, .048),
                               (.81, .048), (.845, .093), (.923, .093), (.965, .04)], brass, 12)
        for j in range(3):
            p.disk((0, .34+j*.166, 0), Y, .052, .089, porcelain, 12)
        for dx in (.10, .19):
            p.beam((dx*side, .10, -.035), (dx*side, .83, -.035), .011, iron)
        for j in range(8):
            p.beam((.10*side, .17+.09*j, -.035), (.19*side, .17+.09*j, -.035), .01, brass)
        p.disk((0, .872, .08), Z, .045, .286, gold)
        p.disk((0, .872, .129), Z, .124, .061, iron, 20)
        p.disk((0, .872, .219), Z, .093, .032, gold, 20)
        p.finish()
        arm = Part("SemaphoreArm%d" % i, (x, 1.772, z+.18))
        arm.box((side*.15, 0, 0), (.655, .13, .033), brass, .009)
        for sign, length, finish in [(1, .415, red), (-1, .153, mint)]:
            arm.box((side*sign*(length*.5+.025), 0, .021), (length, .104, .016), finish, .005)
        for a in (.313, .391):
            arm.box((side*a, 0, .032), (.042, .105, .009), porcelain)
        arm.finish()
        lamp = Part("SignalLens%d" % i, (x, 1.772, z+.242))
        lamp.disk((0, 0, 0), Z, .07, .026, red, 20)
        lamp.finish()


def desk():
    p = Part("DispatchConsole")
    for y, h, w, d, finish in [(.961, .122, 5.44, .93, walnut), (1.035, .038, 5.38, .907, gold),
                                (1.104, .115, 5.28, .833, wood), (1.17, .031, 5.14, .787, brass),
                                (1.19, .022, 5.07, .75, iron)]:
        p.box((0, y, 3.044), (w, h, d), finish, .025)
    for side in SIDES:
        for x in (.82, 2.421):
            for z in (2.775, 3.299):
                p.disk((side*x, 1.216, z), Y, .047, .031, gold, 10)
            p.box((side*x, 1.214, 3.037), (.021, .024, .415), brass)
    for i, colour in enumerate((ruby, jade, amber)):
        x, z = (i-1)*1.615, 2.913
        p.box((x, 1.219, z), (1.22, .035, .415), brass, .014)
        p.box((x, 1.246, z), (1.12, .029, .34), walnut, .013)
        for side in SIDES:
            p.disk((x, 1.39, z+side*.124), Z, .125, .066, brass, 24)
            p.box((x, 1.31, z+side*.124), (.222, .117, .059), gold, .012)
            p.disk((x, 1.39, z+side*.159), Z, .082, .019, iron)
            for j in range(4):
                p.box((x+side*(.28+j*.071), 1.267, z), (.023, .012, .108+.025*j), gold)
        p.disk((x, 1.39, z), Z, .043, .382, gold)
        p.box((x, 1.224, 3.284), (1.04, .045, .254), gold, .02)
        lever = Part("Lever%d" % i, (x, 1.39, z))
        lever.disk((0, 0, 0), Z, .098, .16, iron, 20)
        lever.turn((0, 0, 0), Y, [(.071, .066), (.14, .066), (.174, .036),
                                   (.365, .036), (.411, .078), (.438, .078)], gold)
        lever.ball((0, .516, 0), .145, colour, 20)
        lever.disk((0, .516, 0), Y, .148, .036, gold, 24)
        lever.disk((0, .657, 0), Y, .054, .017, gold)
        lever.finish().rotation_euler.y = -.50
        plate = Part("KeyPlate%d" % i, (x, 1.255, 3.284))
        plate.box((0, 0, 0), (.989, .018, .217), colour, .008)
        plate.finish()
    p.finish()


def parcel(title, at, parent=None):
    p = Part(title, at, parent)
    p.box((0, .078, 0), (.255, .156, .204), porcelain, .019)
    p.box((0, .079, 0), (.264, .036, .212), ruby, .01)
    for side in SIDES:
        p.box((side*.081, .081, 0), (.027, .164, .215), brass, .006)
    for sign in SIDES:
        p.disk((0, .081, sign*.111), Z, .032, .009, gold, 10)
    return p.finish()


def depots():
    for i, (name, colour, x) in enumerate([("Mail", ruby, -4.34), ("Clock", blue, -.448),
                                            ("Aurora", jade, .448), ("Annex", amber, 4.34)]):
        z = 1.967
        p = Part(name+"Depot", (x, .9, z))
        p.box((0, .055, .074), (.93, .11, 1.03), slate, .027)
        p.box((0, .12, .072), (.91, .023, 1.01), gold, .009)
        p.box((0, .36, -.028), (.761, .468, .685), porcelain, .022)
        for side in SIDES:
            for j in range(3):
                p.box((side*.386, .369, -.238+.207*j), (.024, .289, .162), brass, .009)
                p.box((side*.401, .37, -.238+.207*j), (.015, .217, .13), light, .007)
            p.box((side*.345, .36, .324), (.066, .46, .093), colour, .011)
            p.box((side*.345, .36, .375), (.024, .46, .014), brass)
        p.box((0, .363, .335), (.685, .311, .061), gold, .016)
        p.box((0, .364, .364), (.656, .277, .035), iron, .013)
        p.box((0, .61, -.028), (.886, .051, .802), gold, .016)
        if i == 3:
            p.turn((0, 0, -.028), Y, [(.632, .392), (.70, .363), (.8, .29), (.87, .16), (.9, .076)], colour, 24)
            p.disk((0, .707, -.028), Y, .36, .021, gold, 24)
        else:
            p.loft([[(sx*w, y, -.028+sz*d) for sx, sz in [(-1,-1), (1,-1), (1,1), (-1,1)]]
                    for w, y, d in [(.436, .634, .396), (.43, .678, .387), (.259, .82, .197)]], colour)
            p.box((0, .831, -.028), (.55, .026, .421), brass, .011)
            for side in SIDES:
                p.beam((side*.43, .677, .356), (side*.26, .819, .171), .012, gold)
            for j in range(i+1):
                p.box(((j-i*.5)*.136, .74, .297), (.091, .12, .069), colour, .012)
                p.box(((j-i*.5)*.136, .738, .337), (.056, .066, .018), light)
        p.disk((0, .895, -.028), Y, .126, .109, gold)
        p.disk((0, 1.068, -.028), Y, .132, .036, gold)
        depot = p.finish()
        if i in (1, 2):
            depot.scale.x = .89
        lamp = Part(name+"Lamp", (x, 1.904, z-.028))
        lamp.disk((0, 0, 0), Y, .104, .121, light, 12)
        lamp.finish()
        beacon = Part(name+"Beacon", (x, 2.24, z-.028))
        beacon.turn((0, 0, 0), Y, [(-.169, .008), (0, .144), (.156, .008)], light, 5)
        beacon.disk((0, 0, 0), Y, .155, .029, gold, 5)
        beacon.finish().hide_render = i != 1
        parcel(name+"Parcel", (x, 1.032, z+.473)).hide_render = True



def bogie(index, z):
    p = Part("Bogie%d" % index, (0, 1, z))
    p.box((0, .102, 0), (.219, .057, .175), iron, .009)
    p.disk((0, .132, 0), Y, .075, .047, brass)
    for s in SIDES:
        p.box((s*.104, .064, 0), (.022, .042, .172), steel, .007)
        for dz in (-.062, .062):
            for h in (.083, .098, .113):
                p.disk((s*.106, h, dz), Y, .017, .008, brass, 8)
    parent = p.finish()
    p = Part("Wheelset%d" % index, (0, .065, 0), parent)
    p.disk((0, 0, 0), X, .021, .375, steel, 12)
    for s in SIDES:
        p.turn((0, 0, 0), X*s, [(.121, .059), (.125, .065), (.175, .065), (.18, .06)], steel, 24)
        p.disk(X*(s*.181), X, .052, .009, iron, 24)
        for j in range(8):
            d = Y*cos(j*pi/4)+Z*sin(j*pi/4)
            p.box(X*(s*.188)+d*.03, (.007, .046, .009), ruby if index < 2 else brass, 0, X, d)
        p.disk(X*(s*.196), X, .019, .014, gold, 12)
        p.disk(X*(s*.196)+Y*.035, X, .009, .011, gold, 8)
    p.finish()


def roof(p, centre, half_length, half_width, height, finish):
    # Barrel roof, closed flat at the underside, gold seams set on the curve.
    outline = [(half_width*cos(j*pi/16), height*sin(j*pi/16)) for j in range(17)]
    p.loft([[V(centre)+X*x+Y*y+Z*z for x, y in outline] for z in (-half_length, half_length)], finish)
    for end in SIDES:
        p.loft([[V(centre)+X*(x*1.012)+Y*(y+.004)+Z*(end*z) for x, y in outline]
                for z in (half_length-.017, half_length+.002)], gold)


def locomotive(z):
    p = Part("MidnightExpress", (0, 1, z))
    p.box((0, .168, 0), (.364, .044, .747), iron, .009)
    p.box((0, .198, -.012), (.398, .023, .734), ruby, .008)
    p.box((0, .214, 0), (.413, .014, .746), gold)
    # Five-band boiler, firebox, headlamp, smokebox door and fluted cowcatcher.
    p.disk((0, .326, .088), Z, .133, .497, jade, 32)
    for j in range(5):
        p.disk((0, .326, -.108+j*.103), Z, .14, .018, gold, 32)
    for face, r, finish in [(.331, .137, iron), (.344, .122, brass), (.357, .108, black),
                             (.368, .078, gold), (.379, .064, light)]:
        p.disk((0, .326, face), Z, r, .016, finish, 24)
    for j in range(12):
        d = X*cos(tau*j/12)+Y*sin(tau*j/12)
        p.disk(V((0, .326, .371))+d*.094, Z, .006, .012, gold, 6)
    p.box((0, .172, .358), (.411, .052, .047), ruby, .009)
    for j in range(-5, 6):
        p.beam((j*.033, .152, .37), (j*.037, .071, .406-abs(j)*.006), .009, brass)
    p.box((0, .07, .389), (.39, .023, .036), gold, .006)
    p.turn((0, 0, .20), Y, [(.448, .072), (.478, .072), (.494, .049), (.546, .059),
                               (.586, .09), (.61, .091)], brass, 24)
    p.disk((0, .606, .20), Y, .098, .024, gold, 24)
    p.disk((0, .619, .20), Y, .069, .005, black, 24)
    p.turn((0, 0, -.008), Y, [(.443, .067), (.49, .064), (.523, .051), (.539, .021)], gold)
    p.box((0, .346, -.251), (.343, .272, .25), ruby, .019)
    for side in SIDES:
        for j in (-1, 1):
            p.box((side*.174, .388, -.253+j*.054), (.018, .131, .098), brass, .007)
            p.box((side*.185, .388, -.253+j*.054), (.012, .106, .074), light, .006)
            p.box((side*.078, .388, -.122 if j > 0 else -.38), (.115, .115, .016), light, .007)
        p.box((side*.177, .268, -.251), (.013, .018, .248), gold)
        p.disk((side*.156, .27, .10), Z, .018, .449, brass, 12)
        for j in range(3):
            p.beam((side*.15, .295, -.063+j*.133), (side*.15, .372, -.063+j*.133), .009, gold)
        p.beam((side*.15, .372, -.10), (side*.15, .372, .251), .009, gold)
        p.disk((side*.147, .186, .387), Z, .026, .025, light, 12)
    p.box((0, .488, -.25), (.396, .026, .277), gold, .008)
    roof(p, (0, .501, -.25), .14, .202, .061, iron)
    p.box((0, .559, -.251), (.189, .023, .139), brass, .007)
    p.finish()


def coach(index, z):
    p = Part("PullmanRuby" if index == 0 else "PullmanJade", (0, 1, z))
    finish = ruby if index == 0 else jade
    p.box((0, .167, 0), (.35, .04, .637), iron, .008)
    p.box((0, .306, 0), (.34, .252, .599), finish, .016)
    p.box((0, .346, 0), (.35, .13, .611), porcelain, .008)
    for h in (.193, .267, .418):
        p.box((0, h, 0), (.361, .014, .623), gold)
    for side in SIDES:
        for j in range(-2, 3):
            x = side*.179
            p.box((x, .345, j*.112), (.015, .122, .096), brass, .006)
            p.box((x+side*.01, .345, j*.112), (.009, .101, .078), light, .004)
            p.box((x+side*.016, .373, j*.112), (.006, .008, .083), iron)
            p.box((side*.173, .23, j*.112), (.009, .04, .088), brass, .004)
        p.box((0, .306, side*.31), (.129, .228, .023), iron, .009)
        p.box((0, .346, side*.324), (.096, .112, .009), light, .004)
        for sx in SIDES:
            p.beam((sx*.111, .21, side*.316), (sx*.111, .409, side*.316), .008, brass)
        p.box((side*.189, .216, 0), (.023, .016, .617), gold, .004)
    roof(p, (0, .431, 0), .335, .199, .066, iron)
    p.box((0, .493, 0), (.21, .035, .509), gold, .009)
    for dz in (-.207, .207):
        p.disk((0, .518, dz), Y, .037, .026, brass, 12)
    if index:
        for s in SIDES:
            p.disk((s*.134, .253, -.313), Z, .023, .027, red, 10)
    parent = p.finish()
    if not index:
        parcel("Luggage", (0, .511, 0), parent)


def train():
    z = float(re.search(r"const STAGED_Z := ([-.\d]+)", VIEW)[1])
    offsets = json.loads(re.search(r"const AXLES := (\[.*\])", VIEW)[1])
    for i, s in enumerate(offsets):
        bogie(i, z-s)
        if i in (1, 3):
            p = Part("Drawbar%d" % (i//2), (0, 1.145, z-(s+offsets[i+1])*.5))
            p.box((0, 0, 0), (.045, .022, 1), brass)
            p.finish().scale.y = offsets[i+1]-s
    locomotive(z-offsets[1]/2)
    for i in range(2):
        coach(i, z-(offsets[2+2*i]+offsets[3+2*i])*.5)


def pose_preview():
    """Pose the exported rig on the tight inner curve for the detail preview."""
    import bisect
    points = sample_span("FORK") + sample_span("INNER")[1:]
    lengths = [0.0]
    for a, b in zip(points, points[1:]):
        lengths.append(lengths[-1]+(b-a).length)

    def at(s):
        j = bisect.bisect_left(lengths, s)
        return points[j-1].lerp(points[j], (s-lengths[j-1])/(lengths[j]-lengths[j-1]))+Y

    def pose(name, pos, forward):
        obj = bpy.data.objects[name]
        obj.location = xyz(pos)
        obj.rotation_euler.z = atan2(forward.x, forward.z)
        return obj

    wheels = []
    for i, offset in enumerate(json.loads(re.search(r"const AXLES := (\[.*\])", VIEW)[1])):
        distance = lengths[96]+1.13-offset
        wheels.append(at(distance))
        pose("Bogie%d" % i, wheels[i], at(distance+.007)-at(distance-.007))
    for i, title in enumerate(["MidnightExpress", "PullmanRuby", "PullmanJade"]):
        a, b = wheels[2*i:2*i+2]
        pose(title, (a+b)*.5, a-b)
        if i:
            link = wheels[2*i-1]-a
            pose("Drawbar%d" % (i-1), a+link*.5+Y*.145, link).scale.y = link.length
    bpy.data.objects["SwitchBlade0"].rotation_euler.z = .24
    bpy.data.objects["Lever0"].rotation_euler.y = .50
    bpy.data.objects["SemaphoreArm0"].rotation_euler.y = -.93


def render():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 6
    scene.cycles.use_denoising = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x, scene.render.resolution_y = 1440, 900
    scene.world = bpy.data.worlds.new("Twilight")
    scene.world.color = (.16, .22, .34)
    for pos, power, colour, width in [((-4, 8, 4), 830, (1, .78, .54), 5), ((4, 6, -4), 670, (.54, .77, 1), 4),
                                      ((0, 4, 5), 310, (1, .87, .74), 4)]:
        bpy.ops.object.light_add(type="AREA", location=xyz(pos))
        ob = bpy.context.object
        ob.data.energy, ob.data.size, ob.data.color = power, width, colour
        ob.rotation_euler = (xyz((0, 1, 0))-ob.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    for title, loc, target, lens in [("table", (0, 8.30, 7.70), (0, 1, -.42), 24.12),
                                     ("engine", (1.22, 1.96, -1.84), (0, 1.34, -2.88), 45),
                                     ("turnout", (4.68, 3.17, 2.85), (1.31, 1.22, .08), 55)]:
        if title == "turnout":
            pose_preview()
        cam.location = xyz(loc)
        cam.rotation_euler = (xyz(target)-cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        scene.render.filepath = str(Path(tempfile.gettempdir()) / ("express_junction_"+title+".png"))
        bpy.ops.render.render(write_still=True)


table()
track()
portal()
clock()
landscape()
signals()
desk()
depots()
train()
OUT.parent.mkdir(exist_ok=True, parents=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                          export_animations=False, export_cameras=False, export_lights=False)
with OUT.open("rb") as file:
    magic, version, length, size, chunk = struct.unpack("<4s4I", file.read(20))
    assert magic == b"glTF" and version == 2 and length == OUT.stat().st_size
    gltf = json.loads(file.read(size))
    names = {node["name"] for node in gltf["nodes"]}
    assert names == {o.name for o in bpy.context.scene.objects}
    print("Clocktower Junction:", length, "bytes,", len(names), "parts")
if "--render" in sys.argv:
    render()
