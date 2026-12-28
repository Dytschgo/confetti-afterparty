"""Blender 5.3 -b --factory-startup --python-exit-code 1 -P scripts/blender/minigame_tidal_whale.py [-- proof.png]

Coordinates in metres, engine convention (+Y dorsal, -Z forward). Each rigid
piece is batched about its actual joint. Only the caudal stock deforms.
"""
import json
from math import atan, cos, exp, pi, sin, sqrt, tau
from pathlib import Path
from random import Random
import struct
import sys

import bmesh
import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "assets/props/minigames/tidal_whale.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = Random(1337)


def xyz(p):
    x, y, z = p
    return Vector((x, -z, y))


def dye(hexcode):
    return Vector(tuple((int(hexcode[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4)))


def finish(name, code, metal=0, rough=.38, glow=0, alpha=1, painted=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    pins = tree.nodes.get("Principled BSDF").inputs
    color = (*dye(code), 1)
    pins["Base Color"].default_value = color
    pins["Metallic"].default_value = metal
    pins["Roughness"].default_value = rough
    pins["Alpha"].default_value = alpha
    if painted:
        vc = tree.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Pigment"
        tree.links.new(vc.outputs[0], pins["Base Color"])
    if glow:
        pins["Emission Color"].default_value = color
        pins["Emission Strength"].default_value = glow
    return mat


skin = finish("Moonlit countershading", "ffffff", rough=.32, painted=True)
light = finish("Photophores", "60fff4", glow=1.65)
ice = finish("Ice blue", "60bdff", glow=.64)
honey = finish("Lamp amber", "ffb957", glow=.85)
dark = finish("Pupil", "061327", rough=.15)
gold = finish("Chased brass", "f7b356", .67, .24, .1)
copper = finish("Antique bronze", "aa5c38", .52, .34)
teal = finish("Petrol enamel", "0a3546", .28)
glass = finish("Smoked crystal", "8ceeff", .08, .11, alpha=.19)
kelp = finish("Peacock kelp", "108687")
leaf = finish("Malachite", "39c7a6")
rock = finish("Basalt", "183654")
coral = finish("Fire coral", "e05369", glow=.18)
pink = finish("Polyp", "ff9585", glow=.72)
purple = finish("Amethyst", "8354b8", glow=.24)
navy, blue, sky, milk = map(dye, ("101b48", "185083", "54cbda", "d4f2ef"))


def root(name):
    obj = bpy.data.objects.new(name, None)
    scene.collection.objects.link(obj)
    return obj


class Part:
    """Closed, lofted sections with shared rings and a small material palette."""
    def __init__(self):
        self.points, self.faces, self.ids, self.mats, self.colors = [], [], [], [], []

    def loft(self, rows, n, fn, mat, closed=False):
        if mat not in self.mats:
            self.mats.append(mat)
        start = len(self.faces)
        first = len(self.points)
        for i in range(rows + (not closed)):
            for j in range(n):
                val = fn(i / rows, tau * j / n)
                if mat == skin:
                    val, tint = val
                else:
                    tint = (1, 1, 1)
                self.points.append(xyz(val))
                self.colors.append((*tint, 1))
        for i in range(rows):
            a = first + i * n
            b = first if closed and i == rows-1 else a+n
            for j in range(n):
                k = (j+1) % n
                self.faces.append((a+j, a+k, b+k, b+j))
        if not closed:
            self.faces.extend((tuple(range(first+n-1, first-1, -1)), tuple(range(b, b+n))))
        self.ids.extend([self.mats.index(mat)] * (len(self.faces) - start))

    def egg(self, p, r, mat, n=10):
        def pt(t, a):
            b = (t-.5) * (pi-.08)
            return (p[0]+r[0]*cos(b)*cos(a), p[1]+r[1]*sin(b), p[2]+r[2]*cos(b)*sin(a))
        self.loft(max(4, n//2), n, pt, mat)

    def wire(self, fn, radius, mat, count=12, n=7, loop=False):
        points = [Vector(fn(i/count)) for i in range(count+1)]
        frames = []
        axis = Vector((0, 0, 1))
        for i, p in enumerate(points):
            v = (points[1 if i == count and loop else min(i+1, count)] -
                 points[-2 if not i and loop else max(i-1, 0)]).normalized()
            if abs(axis.dot(v)) > .999:
                axis = Vector((1, 0, 0))
            side = v.cross(axis).normalized()
            axis = side.cross(v).normalized()
            r = radius(i/count) if callable(radius) else radius
            frames.append((p, axis*r, side*r))
        def pt(t, a):
            p, u, v = frames[round(t*count)]
            return p + u*cos(a) + v*sin(a)
        self.loft(count, n, pt, mat, loop)

    def rod(self, a, b, radius, mat, n=8):
        self.wire(lambda t: Vector(a).lerp(Vector(b), t), radius, mat, 1, n)

    def ring(self, x, y, z, radius, width, mat, start=0, arc=tau, steps=48):
        self.wire(lambda t: (x+radius*cos(start+t*arc), y+radius*sin(start+t*arc), z),
                  width, mat, steps, loop=arc == tau)

    def mount(self, name, parent=None, origin=(0, 0, 0)):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([p-xyz(origin) for p in self.points], [], self.faces)
        for mat in self.mats:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set("material_index", self.ids)
        assert not mesh.validate(), name
        bm = bmesh.new()
        bm.from_mesh(mesh)
        assert all(e.is_manifold for e in bm.edges), name
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        if skin in self.mats:
            layer = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="POINT")
            layer.data.foreach_set("color", [v for c in self.colors for v in c])
        for f in mesh.polygons:
            f.use_smooth = True
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        obj.parent = parent
        obj.location = xyz(origin)
        return obj


def ease(a, b, x):
    f = max(0, min(1, (x-a)/(b-a)))
    return f*f*(3-2*f)


# Longitudinal sections: distance aft, spine elevation, beam radius, back, throat.
sections = [
    (-4.60, .10, .045, .04, .05), (-4.51, .10, .32, .16, .21),
    (-4.18, .09, .60, .28, .40), (-3.38, .06, .86, .49, .67),
    (-2.53, .03, .99, .82, .93), (-1.68, .02, 1.04, .99, 1.03),
    (-.80, .05, .95, .96, .93), (.30, .08, .76, .82, .71),
    (1.32, .08, .55, .68, .53), (2.12, .05, .38, .48, .39),
    (3.02, .00, .23, .29, .26), (3.50, 0, .21, .17, .16),
    (3.73, 0, .18, .09, .085), (3.86, 0, .045, .023, .021)]


def surface(z, a):
    i = next(k for k in range(len(sections)-1) if z <= sections[k+1][0]+1e-6)
    l, p, q, r = [sections[max(0, min(len(sections)-1, k))] for k in (i-1, i, i+1, i+2)]
    span = q[0]-p[0]
    t = (z-p[0])/span
    mid, beam, up, down = [p[k]+(q[k]-p[k])*t*t*(3-2*t)+span*t*(1-t)*(
        (1-t)*(q[k]-l[k])/(q[0]-l[0])-t*(r[k]-p[k])/(r[0]-p[0])) for k in range(1, 5)]
    c = cos(a)
    pleat = ease(-4.58, -3.6, z)*ease(.2, -1.8, z)*ease(-.12, -.4, c)*(.5+.5*cos(a*32))**3
    x = sin(a)*(beam-.026*pleat)
    y = mid+c*((up if c > 0 else down)-.036*pleat)
    wav = sin(4*z+2*sin(3*a))*.045 + .025*cos(16*z+5*a)
    tint = navy.lerp(blue, ease(.97, -.21, c)).lerp(sky, .18*ease(.15, -.26, c))
    tint = tint.lerp(milk, ease(-.18+wav, -.43+wav, c))
    tint *= .94-.41*pleat+.06*sin(8*z+4*sin(9*a))+.035*cos(21*z+17*a)
    return (x, y, z), tint


def humpback():
    animal = root("Whale")
    h = Part()
    h.loft(106, 96, lambda t, a: surface(-4.6+8.46*t**1.33, a), skin)
    h.loft(16, 16, lambda t, a: ((.105*(1-.94*t)*sin(a), .60+.53*t,
           1.44+.67*t*t+(.55*(1-t)**2+.018)*cos(a)), navy.lerp(blue, t)), skin)
    for s in (-1, 1):
        def flank(z, a):
            return surface(z, s*a)[0]
        # Underhung lips continue around the rostrum. Amber irises and catchlights.
        h.wire(lambda t: flank(-2.52-2.078*t, 1.87-.43*t+.095*sin(t*tau)),
               lambda t: .009+.019*sin(pi*t), dark, 36)
        x, y, z = flank(-2.46, 1.61)
        for inset, width, height, depth, mat in [(0, .13, .12, .176, dark),
                (.081, .063, .088, .099, honey), (.112, .048, .069, .071, dark)]:
            h.egg((x+s*inset, y, z), (width, height, depth), mat, 18)
        h.egg((x+s*.155, y+.034, z-.022), (.013, .018, .019), light)
        h.egg(flank(-2.65, .118), (.039, .018, .151), dark)
        for row in range(3):
            for j in range(6):
                p = flank(-3.22-.224*j, .22+.443*row+.09*sin(3*j))
                h.egg(p, (.053, .048, .076), ice if row == 2 and j%2 else teal)
        # Constellations graduate into two interrupted ribbons along the lateral line.
        for row in range(3):
            for j in range(38):
                u = (j+.29*row)/38
                a = .92+.187*row+.16*sin(9*u+row*.6)+.04*sin(23*u)
                p = flank(-3.05+6.43*u, a)
                r = (.014+.028*sin(pi*u)**.5)*(.48+.52*cos(.61*j+row)**2)
                h.egg(p, (r, r, r*(1.25+1.3*row)), light if row == 2 or j%5 == 0 else ice, 7)
        for j in range(44):
            p = flank(rng.uniform(-2.54, 2.38), rng.uniform(.18, .93))
            r = rng.uniform(.009, .026)
            h.egg(p, (r, r, r*1.6), ice, 6)
        fin = Part()
        def paddle(t, a):
            # The humerus sits inside the torso. The leading edge has rounded tubercles.
            chord = (.345+.142*sin(t*pi)-.19*t)*(.06+.94*sqrt(ease(1, .79, t)))
            d = chord*cos(a)-.045*max(0, -cos(a))**4*sin(t*17*pi)*sin(t*pi)
            tint = blue.lerp(milk, ease(.12, .45, t+.05*cos(9*tau*t))).lerp(navy, ease(.68, 1, t))
            return (s*(.79+1.95*t-.32*d), -.20-.93*t+.36*t**4+.13*(1-.94*t)*sin(a)-d*.44,
                    -1.53+1.60*t+.78*t*t+d), tint
        fin.loft(48, 18, paddle, skin)
        for j in range(10):
            p = paddle(.20+j*.079, pi)[0]
            fin.egg(p, (.032, .03, .052), light)
        fin.mount("PectoralL" if s < 0 else "PectoralR", animal, (.79*s, -.20, -1.53))
    body = h.mount("WhaleBody", animal)
    basis = body.shape_key_add(name="Basis")
    for sign, name in [(1, "Crest"), (-1, "Trough")]:
        key = body.shape_key_add(name=name, from_mix=False)
        key.value = 0
        for v, base in zip(key.data, basis.data):
            u = max(0, (-base.co.y-.20)/3.30)
            v.co.z = base.co.z + sign*.72*u*u
    # One continuous, notched foil across the caudal joint, with no centre seam.
    tail = Part()
    def foil(t, a):
        u = abs(2*t-1)
        fore = 3.27+.51*u+.85*u*u
        aft = 3.90+.43*ease(0, .30, u)+.33*u**3+.022*sin(15*pi*u)*sin(pi*u)
        d = (aft-fore)*.5
        tint = navy.lerp(blue, .5+.5*sin(pi*u)).lerp(milk, ease(-.18, -.67, sin(a)))
        tint = tint.lerp(sky, ease(.82, 1, cos(a)))
        return ((2*t-1)*1.64, .11*sin(pi*u)-.16*u**3+d*(.24*sin(a)-.09*cos(a)),
                fore+d*(1+cos(a))), tint
    tail.loft(84, 18, foil, skin)
    for s in (-1, 1):
        for i in range(16):
            p = foil(.5+s*(.07+.026*i), 0)[0]
            tail.egg(p, (.028, .021, .036), light if i%3 else ice, 7)
    tail.mount("TailFluke", animal, (0, 0, 3.50))
    return animal


def instrument():
    # A pair of these gimballed receivers is mounted to the camera carriage.
    console = root("Hydrophone")
    m = Part()
    for r, z, width, mat in [(.161, -.052, .022, copper), (.16, -.032, .015, gold),
            (.141, -.018, .018, teal), (.126, .002, .007, gold), (.113, .002, .003, light),
            (.082, .003, .002, copper), (.029, .005, .004, gold)]:
        m.ring(0, 0, z, r, width, mat, steps=64)
    m.rod((0, 0, -.095), (0, 0, -.003), .151, teal, 64)
    for i in range(45):
        a = -.78+i*(pi+1.56)/44
        radius = .084 if i%4 == 0 else .096
        m.rod((radius*cos(a), radius*sin(a), .004), (.107*cos(a), .107*sin(a), .004),
              .0026 if i%4 == 0 else .0014, honey if i%4 == 0 else ice)
    for k in range(16):
        a = tau*k/16
        x, y = .146*cos(a), .146*sin(a)
        m.egg((x, y, -.001), (.0075, .0075, .005), gold)
        m.rod((x-.003, y-.003, .004), (x+.003, y+.003, .004), .001, teal)
    for i in range(-6, 7):
        h = .005+.009*(.5+.5*cos(i*2.25))+.01*exp(-.4*i*i)
        m.rod((i*.007, -.054-h*.5, .003), (i*.007, -.054+h*.5, .003), .0015, light)
    # Bourdon tubes, knurled tuning wheels and the slotted receiver grille.
    for s in (-1, 1):
        for j in range(3):
            m.wire(lambda t: (s*(.095+.19*t), -.117-.014*j-.065*sin(pi*t), -.061),
                   .006, gold if j == 0 else copper, 24)
        x = .195*s
        m.rod((x, -.08, -.104), (x, -.08, -.012), .052, teal, 32)
        m.ring(x, -.08, -.01, .048, .006, gold)
        for j in range(24):
            a = tau*j/24
            u, v = x+.047*cos(a), -.08+.047*sin(a)
            m.rod((u, v, -.066), (u, v, -.014), .005, copper)
        for j in range(-3, 4):
            w = sqrt(.035**2-(j*.01)**2)
            m.rod((x-w, -.08+.01*j, -.009), (x+w, -.08+.01*j, -.009), .0024, gold)
    m.egg((0, 0, .017), (.121, .121, .009), glass, 48)
    m.mount("CrystalReceiver", console)
    n = Part()
    n.rod((0, -.033, .009), (0, .097, .009), lambda t: .007-.006*t, honey)
    n.egg((0, 0, .01), (.015, .015, .007), gold)
    n.egg((0, 0, .016), (.008, .008, .003), light)
    n.mount("TuningNeedle", console)
    return console


def garden():
    reef = root("KelpArch")
    m = Part()
    def bow(t):
        return Vector((9*cos(pi*t), 14*sin(pi*t), 1.2*sin(t*tau)))
    for j in range(4):
        def stem(t):
            a = 7*pi*t+j*pi*.5
            return bow(t)+Vector((.48*cos(a)*cos(t*pi), .48*cos(a)*sin(t*pi), .48*sin(a)))
        m.wire(stem, lambda t: .12+.25*cos(t*pi)**2, kelp if j%2 else leaf, 80, 9)
        for i in range(15):
            t = .035+.93*(i+j*.22)/15
            p = stem(t)
            d = Vector((cos(t*pi)*(-1)**j, .35+sin(t*pi)*(-1)**j, rng.uniform(-.85, .55)))
            length = rng.uniform(.82, 2.25)
            side = Vector((-d.y, d.x, 0)).normalized()
            def blade(u, a):
                center = p+length*(d*u+Vector((.15*sin(pi*u), .69*u*u, .19*sin(5*u))))
                w = .014+.25*sin(pi*u)**.72
                return center+side*(w*cos(a))+Vector((0, 0, w*.24*sin(a)))
            m.loft(9, 7, blade, leaf if i%3 else kelp)
            m.egg(blade(.93, 0), (.068, .112, .068), ice if i%2 else light, 7)
    m.mount("BraidedKelp", reef)
    m = Part()
    for s in (-1, 1):
        for i in range(11):
            p = (9*s+rng.uniform(-2, 2), rng.uniform(-.25, .4), rng.uniform(-1.35, 1.35))
            m.egg(p, (rng.uniform(1, 2), rng.uniform(.7, 1.8), 1.42), rock, 9)
        for i in range(7):
            mat = coral if i%3 else purple
            x = 9*s+rng.uniform(-3, 3)
            p = Vector((x, .45, 1.1+.32*cos(i*3)))
            def twig(p, slope, length, depth):
                end = p+length*Vector((sin(slope), cos(slope), rng.uniform(-.31, .31)))
                m.wire(lambda t: p.lerp(end, t)+Vector((.08*sin(pi*t), 0, 0)),
                       lambda t: length*(.106-.044*t), mat, 5, 6)
                m.egg(end, (length*.104,)*3, mat if depth else pink, 7)
                if depth:
                    twig(end, slope*.6+.52, length*.72, depth-1)
                    twig(end, slope*.6-.63, length*.79, depth-1)
            twig(p, rng.uniform(-.7, .7), rng.uniform(.84, 1.61), 3)
    m.mount("CoralFans", reef)
    return reef


def station():
    beacon = root("AcousticBeacon")
    m = Part()
    for radius, width, mat in [(1.46, .088, copper), (1.34, .032, gold), (1.25, .027, light)]:
        m.ring(0, 0, 0, radius, width, mat, steps=64)
    for i in range(12):
        a = tau*i/12
        m.rod((1.32*cos(a), 1.32*sin(a), 0), (1.49*cos(a), 1.49*sin(a), 0), .063, gold)
        m.egg((1.45*cos(a), 1.45*sin(a), .069), (.064, .064, .049), honey)
    m.egg((0, 0, 0), (.14, .19, .14), honey, 16)
    m.rod((0, -1.44, 0), (0, -6.1, 0), .085, copper)
    for s in (-1, 1):
        m.wire(lambda t: (s*(1.135*(1-t)**2), -1.0-1.65*t, 0), .049, gold)
    for y in (-1.54, -2.62, -2.82, -4.9, -5.2):
        m.rod((0, y, 0), (0, y-.12, 0), .157, gold)
    m.egg((0, -5.92, 0), (.91, .56, .75), rock)
    m.mount("ListeningPost", beacon)
    m = Part()
    for i in range(3):
        for s in (-1, 1):
            m.ring(0, 0, .02, .40+.27*i, .035, ice if i == 2 else light,
                   (.5-.5*s)*pi-.74, 1.48, 16)
    m.mount("EchoRings", beacon)
    return beacon



def companions():
    manta = root("Manta")
    m = Part()
    m.loft(36, 36, lambda t, a: ((.67*cos(a)*sin(.06+3.02*t)**.52,
           .24*sin(a)*sin(.06+3.02*t)**.64, -1.02+2.12*t),
           navy.lerp(milk, ease(-.17, -.52, sin(a)))), skin)
    m.wire(lambda t: (0, .08*t-.13*sin(pi*t), .83+1.11*t),
           lambda t: .08-.072*t, teal, 16)
    for s, label in ((-1, "L"), (1, "R")):
        m.wire(lambda t: (s*(.34+.12*sin(4*t)), .12*t*t-.12*sin(3*t), -.65-.68*t),
               lambda t: .14-.1*t, teal, 14)
        # Pale rolled edges along the feeding horns and paired gill slits
        # following the underside, visible when the ray banks above the lens.
        m.wire(lambda t: (s*(.22+.12*sin(4*t)+.09*t), .12*t*t-.12*sin(3*t), -.65-.68*t),
               lambda t: .025-.015*t, leaf, 12)
        for j in range(5):
            def gill(t):
                x = .08+.28*t
                z = -.46+.118*j+.055*sin(pi*t)
                r = sin(.06+3.02*(z+1.02)/2.12)
                return (s*x, -.24*r**.64*sqrt(1-(x/(.67*r**.52))**2), z)
            m.wire(gill, lambda t: .004+.009*sin(pi*t), teal, 8, 5)
        m.egg((s*.44, .055, -.76), (.076, .075, .081), honey)
        m.egg((s*.49, .067, -.787), (.046, .045, .057), dark)
        fin = Part()
        def wing(t, a):
            w = (.76-.69*t)*sqrt(1.01-t)
            return (s*(.37+1.55*t), .18*t**4+w*.20*sin(a), .55*t*t+w*cos(a)), (
                navy.lerp(blue, t).lerp(milk, ease(-.1, -.44, sin(a))).lerp(sky, ease(.86, .99, t)))
        fin.loft(22, 20, wing, skin)
        for j in range(9):
            fin.egg(wing(.18+.08*j, 1.86)[0], (.038, .016, .026), ice, 7)
        fin.mount("Wing"+label, manta, (s*.37, 0, 0))
    m.mount("RayBody", manta)
    tortoise = root("Turtle")
    shell = finish("Hawksbill", "482925")
    jade = finish("Sea jade", "61b580")
    ochre = finish("Scute", "d89147")
    m = Part()
    m.egg((0, 0, 0), (.54, .285, .702), shell, 32)
    m.egg((0, -.068, 0), (.533, .24, .68), ochre, 24)
    # Overlapping scutes conform to the carapace. Each plate has a dark
    # seam, honey-coloured growth rings and a raised chestnut centre.
    amber, chestnut, straw = map(dye, ("ebaa52", "8b3c26", "ffd58b"))
    def scute(cx, cz, width, depth, rotation=0, edge=False):
        def plate(t, a):
            u = round(5*t)
            span = (.96, 1, .91, .75, .64, .16)[u]
            dx, dz = width*span*sin(a), depth*span*cos(a)
            x = cx+dx*cos(rotation)+dz*sin(rotation)
            z = cz+dz*cos(rotation)-dx*sin(rotation)
            r = max(1, sqrt(x*x+z*z)/.995)
            x, z = x/r, z/r
            y = .285*sqrt(max(0,1-x*x-z*z))+(-.045,.008,.021,.023,.028,.044)[u]
            color = (chestnut, amber, straw if edge else amber, chestnut, amber, chestnut)[u]
            return ((x*.54, y, z*.702), color)
        m.loft(5, 6, plate, skin)
    for j in range(-2,3):
        scute(0, j*.332, .37-.035*abs(j), .219)
    for s in (-1,1):
        for j in (-1.5,-.5,.5,1.5):
            scute(s*(.55-.07*abs(j)), j*.31, .272, .227, s*j*.20)
    for j in range(24):
        a = tau*j/24
        scute(.874*sin(a), .874*cos(a), .132, .113, a, True)
    m.egg((0, -.035, -.68), (.142, .12, .24), jade, 14)
    m.egg((0, .008, -.84), (.203, .171, .209), jade, 20)
    m.egg((0, -.052, -.987), (.116, .062, .096), ochre, 14)
    m.wire(lambda t: ((t-.5)*.21, -.053+.012*sin(pi*t), -1.02-.064*sin(pi*t)),
           .007, dark, 12, 5)
    for s, label in ((-1, "L"), (1, "R")):
        m.egg((s*.152, .053, -.91), (.052, .064, .067), ochre, 12)
        m.egg((s*.161, .053, -.91), (.047, .047, .053), dark, 14)
        m.egg((s*.192, .069, -.938), (.009, .009, .012), light, 7)
        m.egg((s*.043, .042, -1.038), (.011, .009, .008), dark, 7)
        for j in range(4):
            m.egg((s*(.11+.026*j), .142-.043*j, -.817), (.029,.016,.037), kelp, 8)
        for front in (True, False):
            p = (s*.306, -.067, -.31 if front else .35)
            f = Part()
            def blade(t, a):
                w = .02+.11*sqrt(ease(1, .53, t))
                return (p[0]+s*t*(.63 if front else .32), p[1]-.13*t+w*.42*sin(a),
                        p[2]+(.26*t*t-.17*t if front else .34*t)+w*cos(a))
            f.loft(16, 12, blade, jade)
            for i in range(4):
                f.egg(blade(.29+i*.147, pi*.5), (.032, .012, .043), kelp, 7)
            f.mount(("Fore" if front else "Hind")+label, tortoise, p)
    m.mount("Carapace", tortoise)

def verify():
    raw = OUT.read_bytes()
    assert struct.unpack_from("<4sII", raw) == (b"glTF", 2, len(raw))
    doc = json.loads(raw[20:20+struct.unpack_from("<I", raw, 12)[0]])
    nodes = {n["name"]: n for n in doc["nodes"]}
    assert set(nodes) == {obj.name for obj in scene.objects}
    assert nodes["TailFluke"]["translation"] == [0, 0, 3.5]
    body = doc["meshes"][nodes["WhaleBody"]["mesh"]]
    assert body["extras"]["targetNames"] == ["Crest", "Trough"]
    assert all(len(p["targets"]) == 2 for p in body["primitives"])
    assert not any(body.get("weights", []))
    for i, key in enumerate(("max", "min")):
        offsets = [doc["accessors"][p["targets"][i]["POSITION"]][key][1] for p in body["primitives"]]
        assert .88 < max(abs(y) for y in offsets) < .89, (key, offsets)
    assert any("COLOR_0" in p["attributes"] for p in body["primitives"])
    tris = sum(doc["accessors"][p["indices"]]["count"]//3
               for mesh in doc["meshes"] for p in mesh["primitives"])
    print("Verified", OUT, len(raw), "bytes,", tris, "triangles,", list(nodes))


def proof(path):
    # Render the exported parts together in a studio arrangement, after export.
    w = bpy.data.objects["Whale"]
    w.rotation_euler = (.10, -.18, -1.17)
    w.location = (-.32, 0, .58)
    body = bpy.data.objects["WhaleBody"]
    body.data.shape_keys.key_blocks["Trough"].value = .86
    tail = bpy.data.objects["TailFluke"]
    tail.location.z = -.72*.86
    tail.rotation_euler.x = atan(.86*.436)
    arch = bpy.data.objects["KelpArch"]
    arch.scale = (.63,)*3
    arch.location = (0, 4, -3.5)
    post = bpy.data.objects["AcousticBeacon"]
    post.scale = (.73,)*3
    post.location = (3.45, 2, -1.36)
    ray = bpy.data.objects['Manta']
    ray.location = (-.92, 0, -1.95)
    ray.rotation_euler = (.52, .25, -.22)
    turtle = bpy.data.objects['Turtle']
    turtle.location = (1.27, 0, -1.83)
    turtle.rotation_euler = (.69, .16, .5)
    receiver = bpy.data.objects["Hydrophone"]
    receiver.location = (-3.7, -2, -1.88)
    receiver.scale = (4.72,)*3
    bpy.data.objects["TuningNeedle"].rotation_euler.y = .7
    scene.world = bpy.data.worlds.new("Water")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get('Background').inputs['Color'].default_value = (.014, .071, .14, 1)
    for loc, power, color in [((-3, -3, 7), 970, (.58, .95, 1)),
                               ((5, -6, 1), 540, (1, .8, .63)), ((1, 4, 6), 1200, (.16, .66, 1))]:
        bpy.ops.object.light_add(type="AREA", location=loc)
        lamp = bpy.context.object
        lamp.rotation_euler = (-lamp.location).to_track_quat("-Z", "Y").to_euler()
        lamp.data.energy, lamp.data.color, lamp.data.size = power, color, 5
    bpy.ops.object.camera_add(location=(0, -17, 2.8))
    scene.camera = cam = bpy.context.object
    cam.rotation_euler = (-cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 11.5
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 5
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1280, 800
    scene.render.resolution_percentage = 100
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


humpback()
instrument()
garden()
station()
companions()
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                          export_vertex_color="ACTIVE", export_texcoords=False, export_morph=True,
                          export_animations=False, export_cameras=False, export_lights=False)
verify()
if "--" in sys.argv:
    proof(sys.argv[sys.argv.index("--")+1])
