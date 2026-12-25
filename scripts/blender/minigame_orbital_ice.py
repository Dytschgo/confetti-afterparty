"""Blender 5.3 --background --factory-startup --python <this file> [-- preview.png]

All dimensions are in the Ice Belt camera frame, Y up, nose down -Z.
Only the jets and the shield stones have offsets. The other mesh origins
are deliberately coincident so the game can use the meshes directly.
"""

import math
import random
import sys
from math import cos, sin, pi, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/minigames/orbital_ice.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
SCENE = bpy.context.scene


def xyz(p):
    return Vector((p[0], -p[2], p[1]))


def finish(name, code, metal, roughness, glow, alpha=1):
    rgb = tuple(((c / 255 + .055) / 1.055) ** 2.4 for c in bytes.fromhex(code))
    mat = bpy.data.materials.new(name)
    if not mat.use_nodes:
        mat.use_nodes = True
    mat.use_backface_culling = True
    mat.diffuse_color = (*rgb, alpha)
    inputs = mat.node_tree.nodes.get("Principled BSDF").inputs
    inputs["Base Color"].default_value = (*rgb, 1)
    inputs["Metallic"].default_value = metal
    inputs["Roughness"].default_value = roughness
    inputs["Emission Color"].default_value = (*rgb, 1)
    inputs["Emission Strength"].default_value = glow
    inputs["Alpha"].default_value = alpha
    if alpha != 1:
        mat.surface_render_method = "BLENDED"
    return mat


GOLD = finish("SunBrass", "f2a640", .78, .24, .39)
EDGE = finish("Champagne", "ffdd93", .63, .2, .54)
IVORY = finish("Porcelain", "fff2d9", .23, .27, .46)
NAVY = finish("Midnight", "162443", .56, .32, .34)
TEAL = finish("Peacock", "08778b", .52, .24, .38)
GLASS = finish("SapphireGlass", "138aae", .41, .1, .28, .74)
SKY = finish("GlacialBlue", "427abe", .28, .22, .51)
ICE = finish("Aquamarine", "50cdef", .23, .19, .6)
FROST = finish("Hoarfrost", "b5f3ff", .18, .26, .7)
SIGNAL = finish("GateSignal", "ffb438", .25, .22, 1.8)
ION = finish("Ion", "42eaff", .18, .19, 1.6)
STAR = finish("Starlight", "e0ffff", .09, .24, 2.1)


class Batch:
    """One game mesh with shared material slots, composed of closed shells."""

    def __init__(self):
        self.points = []
        self.faces = []
        self.slots = []
        self.indices = []

    def face(self, mat, indices):
        if mat not in self.slots:
            self.slots.append(mat)
        self.indices.append(self.slots.index(mat))
        self.faces.append(tuple(indices))

    def sweep(self, rows, mat, loop=False):
        n = len(rows[0])
        start = len(self.points)
        for row in rows:
            assert len(row) == n
            self.points.extend(row)
        for j in range(len(rows) if loop else len(rows) - 1):
            a = start + j*n
            b = start + ((j+1) % len(rows))*n
            for i in range(n):
                k = (i+1) % n
                self.face(mat(j, i) if callable(mat) else mat, (a+i, a+k, b+k, b+i))
        if not loop:
            self.face(mat(0, 0) if callable(mat) else mat, range(start, start+n))
            end = len(self.points)
            self.face(mat(len(rows)-2, 0) if callable(mat) else mat, range(end-n, end))

    def rod(self, a, b, r, mat, sides=8, end=None):
        a, b = Vector(a), Vector(b)
        w = (b-a).normalized()
        u = w.orthogonal().normalized()
        v = w.cross(u)
        self.sweep([[p + size*(cos(i*tau/sides)*u + sin(i*tau/sides)*v)
                     for i in range(sides)] for p, size in ((a, r), (b, end or r))], mat)

    def line(self, points, radius, mat, sides=6):
        for a, b in zip(points, points[1:]):
            self.rod(a, b, radius, mat, sides)

    def hoop(self, radius, width, z, depth, mat, n=96, arc=None, center=(0, 0)):
        # Octagonal chamfered section. The narrow specular flats survive at range.
        angles = [tau*i/n for i in range(n)] if arc is None else [
            arc[0]+(arc[1]-arc[0])*i/n for i in range(n+1)]
        profile = [(-1, -.55), (-.58, -1), (.58, -1), (1, -.55),
                   (1, .55), (.58, 1), (-.58, 1), (-1, .55)]
        self.sweep([[(center[0]+cos(a)*(radius+u*width/2),
                      center[1]+sin(a)*(radius+u*width/2), z+v*depth/2)
                     for u, v in profile] for a in angles], mat, arc is None)

    def plate(self, outline, z, depth, mat, angle=0):
        self.sweep([[(x*cos(angle)-y*sin(angle), x*sin(angle)+y*cos(angle), h)
                     for x, y in outline] for h in (z, z+depth)], mat)

    def build(self, name, origin=(0, 0, 0)):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([xyz(p) for p in self.points], [], self.faces)
        for mat in self.slots:
            mesh.materials.append(mat)
        for face, index in zip(mesh.polygons, self.indices):
            face.material_index = index
        bm = bmesh.new()
        bm.from_mesh(mesh)
        assert all(edge.is_manifold for edge in bm.edges)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        assert not mesh.validate()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        SCENE.collection.objects.link(obj)
        obj.location = xyz(origin)
        return obj


def ship():
    b = Batch()
    sections = [(-.94, .016, .018, .25), (-.83, .071, .058, .252),
                (-.61, .129, .091, .255), (-.37, .19, .14, .267),
                (-.08, .214, .173, .278), (.21, .204, .163, .283),
                (.39, .166, .131, .285), (.54, .119, .112, .297),
                (.61, .082, .078, .306)]
    rows = [[(rx*cos(i*tau/16), y+ry*sin(i*tau/16), z)
             for i in range(16)] for z, rx, ry, y in sections]

    def paint(j, i):
        if j in (0, 7) or i in (0, 7):
            return GOLD
        return IVORY if i < 8 else (TEAL if i in (8, 15) else NAVY)

    b.sweep(rows, paint)
    for i in (0, 8, 4):
        b.line([row[i] for row in rows], .008, EDGE)
    for j in (2, 6):
        b.line(rows[j]+[rows[j][0]], .006, GOLD)
    # Brass-framed half-dome, dark coaming, pilot's seat and instrument strip.
    canopy = [(-.54, .042, .33, .035), (-.39, .107, .38, .095),
              (-.18, .156, .399, .18), (-.04, .166, .401, .205),
              (.112, .155, .398, .181), (.24, .124, .385, .125),
              (.32, .088, .372, .043)]
    panes = [[(r*cos(i*pi/12), y+h*sin(i*pi/12), z) for i in range(13)]
             for z, r, y, h in canopy]
    b.sweep(panes, GLASS)
    for i in (0, 12):
        b.line([row[i] for row in panes], .014, GOLD)
    for i in (1, 4, 6):
        b.line(panes[i], .009, EDGE)
    b.line([row[6] for row in panes], .006, GOLD)
    b.line([row[3] for row in panes[1:5]], .003, FROST)
    b.rod((0, .422, -.11), (0, .422, .14), .101, NAVY, 12)
    b.rod((-.078, .507, .084), (.078, .507, .084), .031, TEAL)
    b.rod((-.069, .438, -.275), (.069, .438, -.275), .012, ION)

    for s in (-1, 1):
        # Tapered gull wings with a continuous enamel inset and raised leading edge.
        stations = [(.141, .237, -.48, .39, .058), (.274, .244, -.29, .47, .052),
                    (.45, .237, -.05, .516, .04), (.617, .256, .14, .525, .029),
                    (.746, .294, .28, .516, .021)]
        section = [(0, 0), (.09, .76), (.18, .93), (.51, 1), (.60, .97),
                   (.78, .78), (.85, .62), (1, 0), (.76, -.65), (.24, -.95)]
        wing = [[(s*x, y+h*dy, a+(c-a)*t) for t, dy in section]
                for x, y, a, c, h in stations]
        colors = [GOLD, EDGE, IVORY, GOLD, TEAL, EDGE, IVORY, NAVY, NAVY, GOLD]
        b.sweep(wing, lambda j, i: colors[i])
        b.line([r[0] for r in wing], .011, EDGE)
        b.line([r[7] for r in wing], .012, GOLD)
        # Upturned swept fins, inset running lights and wingtip lanterns.
        blade = [(.716, .275, .235), (.75, .501, .521), (.758, .517, .615),
                 (.737, .281, .515)]
        b.sweep([[(s*(x+d), y, z) for x, y, z in blade] for d in (-.017, .017)], TEAL)
        edge = [(s*x, y, z) for x, y, z in blade]
        b.line(edge+[edge[0]], .014, GOLD)
        b.rod(edge[1], edge[2], .018, ION)
        b.rod((s*.738, .323, .529), (s*.754, .48, .596), .009, EDGE)
        # Engine nacelle, longitudinal crystal flutes and stepped nozzle.
        x, y = s*.34, .20
        profile = [(-.42, .022), (-.317, .072), (-.195, .111), (-.106, .119),
                   (.245, .129), (.34, .136), (.48, .137), (.567, .123),
                   (.62, .113), (.674, .122), (.71, .11)]
        panels = [EDGE, ICE, GOLD, IVORY, TEAL, ICE, TEAL, GOLD, NAVY, GOLD]
        b.sweep([[(x+r*cos(tau*i/16), y+r*sin(tau*i/16), z) for i in range(16)]
                 for z, r in profile], lambda j, i: panels[j])
        for z, r in (profile[2], profile[4], profile[5], profile[6], profile[7]):
            b.hoop(r, .018, z, .022, GOLD, 24, center=(x, y))
        for i in range(10):
            a = i*tau/10
            b.rod((x+.136*cos(a), y+.136*sin(a), .34),
                  (x+.137*cos(a), y+.137*sin(a), .48), .006, EDGE, 5)
            b.rod((x+.119*cos(a), y+.119*sin(a), .622),
                  (x+.123*cos(a), y+.123*sin(a), .686), .007, GOLD, 5)
        for radius, w, z, mat in ((.111, .019, .709, EDGE), (.092, .016, .72, NAVY),
                                  (.078, .018, .729, ION)):
            b.hoop(radius, w, z, .024, mat, 24, center=(x, y))
        b.rod((x, y, .709), (x, y, .74), .071, STAR, 16)
        for i in range(3):
            b.rod((s*.115, .389-i*.023, .435), (s*.163, .363-i*.023, .376),
                  .009, GOLD)
    # Astrolabe tail medallion. Visible head-on from the actual chase camera.
    b.hoop(.081, .019, .609, .023, EDGE, 24, center=(0, .306))
    b.rod((0, .306, .608), (0, .306, .625), .073, NAVY, 24)
    b.plate([(cos(i*pi/4)*(.068 if i%2 == 0 else .02),
              .306+sin(i*pi/4)*(.068 if i%2 == 0 else .02)) for i in range(8)],
            .625, .01, ION)
    b.build("Skiff")
    jets = Batch()
    for x in (-.34, .34):
        jets.sweep([[(x+r*cos(i*tau/12), r*sin(i*tau/12), z) for i in range(12)]
                    for z, r in ((0, .059), (.052, .064), (.155, .034), (.31, .002))],
                   lambda j, i: (STAR, ION, ICE)[j] if i%3 else STAR)
    jets.build("TwinPlumes", (0, .20, .74))


def gate():
    b = Batch()
    b.hoop(1.17, .105, .004, .11, SIGNAL)
    b.hoop(1.29, .19, -.043, .117, NAVY)
    b.hoop(1.4, .025, 0, .057, SIGNAL)
    for r in (1.215, 1.376):
        b.hoop(r, .027, .04, .046, GOLD)
    # Cut ice voussoirs, with varied crown facets catching the far light.
    for i in range(32):
        angle = tau*i/32
        extent = pi/32-.008
        cut = [(1.226, -.021), (1.36, -.021), (1.365, .057),
               (1.319, .118 if i%2 else .091), (1.251, .087), (1.226, .045)]
        b.sweep([[(r*cos(a), r*sin(a), z*lift) for r, z in cut]
                 for a, lift in ((angle-extent, .48), (angle-.019, 1),
                                 (angle+extent, .57))],
                lambda j, k: (SKY, SKY, ICE, FROST, ICE, SKY)[k if not j else 5-k])
        if i%4:
            b.hoop(1.438, .032, .013, .04, EDGE, 4, (angle-.059, angle+.059))
    # Four stepped sunburst housings, four shorter diagonal compass needles.
    for i in range(8):
        a = pi*i/4
        length = 1.67 if i%2 == 0 else 1.58
        for sign in (-1, 1):
            for j in range(2):
                y = sign*(.106+j*.049)
                b.plate([(1.32, y), (length-.069-.059*j, y),
                         (length-.125-.059*j, y+sign*.038), (1.33, y+sign*.038)],
                        .011, .078, GOLD if j == 0 else EDGE, a)
        b.plate([(1.173, 0), (1.28, -.119), (length-.103, -.119),
                 (length, 0), (length-.103, .119), (1.28, .119)], .054, .072, GOLD, a)
        b.plate([(1.2, 0), (1.294, -.098), (length-.108, -.098),
                 (length-.024, 0), (length-.108, .098), (1.294, .098)],
                .126, .013, NAVY, a)
        for j in range(1 if i%2 else 2):
            x = 1.229+j*.119
            b.plate([(x, 0), (x+.084, -.078), (x+.151, -.078),
                     (x+.068, 0), (x+.151, .078), (x+.084, .078)], .139, .019, SIGNAL, a)
        x = length-.097
        b.plate([(x-.063, 0), (x, -.054), (x+.064, 0), (x, .054)],
                .139, .022, FROST, a)
    b.build("IceGate")


def halo():
    # Forward of the wing tips even under combined yaw + roll.
    z = -.12
    b = Batch()
    for i in range(6):
        a = pi*(.19+i*.104)
        b.hoop(.867, .016, z, .018, EDGE, 10, (a, a+.094*pi))
        b.hoop(.896, .011, z, .013, ION, 10, (a+.014, a+.092*pi))
    for i in range(21):
        a = pi*(.19+.309*i/10)
        if min(abs(a-t) for t in (pi*.29, pi*.5, pi*.71)) > .085:
            b.rod((.83*cos(a), .83*sin(a), z), (.857*cos(a), .857*sin(a), z),
                  .006, EDGE, 5)
    b.build("ShieldHalo")
    for i, a in enumerate((.71*pi, .5*pi, .29*pi)):
        gem = Batch()
        shape = [(-.109, 0), (0, -.066), (.128, 0), (0, .066)]
        gem.plate(shape, -.022, .043, GOLD, a)
        gem.sweep([[(scale*(u*cos(a)-v*sin(a)), scale*(u*sin(a)+v*cos(a)), z)
                    for u, v in shape] for scale, z in ((.83, .02), (.62, .048), (.05, .076))],
                  lambda j, k: (ICE, ION, STAR, SKY)[k])
        gem.build("Shield%d" % (i+1), (.877*cos(a), .877*sin(a), z))


def comet(index):
    """Irregular eight-shouldered nucleus with radial cleaved hexagonal prisms."""
    rng = random.Random(58303+index)
    b = Batch()
    bands = []
    for y, r, spin in ((-.89, .26, .4), (-.5, .78, .18),
                       (0, 1.04, 0), (.54, .74, .14), (.86, .26, .4)):
        ring = []
        for i in range(8):
            a = i*pi/4+spin
            size = r*rng.uniform(.76, 1.16)
            ring.append((size*cos(a)+.11*y, y+rng.uniform(-.116, .116), size*sin(a)))
        bands.append(ring)
    b.sweep(bands, lambda j, i: rng.choice((SKY, SKY, ICE, FROST)))
    for j in range(6+index):
        a = 2.4*j+.72*index
        w = Vector((cos(a), rng.uniform(-1.3, 1.3), sin(a))).normalized()
        u = w.orthogonal().normalized()
        v = w.cross(u)
        width = rng.uniform(.122, .29)
        tip = rng.uniform(1.02, 1.23)
        b.sweep([[w*d+r*width*(cos(i*pi/3)*u+sin(i*pi/3)*v) for i in range(6)]
                 for d, r in ((.55, .85), (tip-.217, 1), (tip, .095))],
                lambda k, i: (SKY, ICE, FROST)[(k+i)%3])
    assert max(Vector(p).length for p in b.points) < 1.25
    b.build("Comet%d" % (index+1))


def preview(path):
    # Staging happens after export and cannot introduce lights or camera nodes in the GLB.
    for obj in list(SCENE.objects):
        if obj.name == "IceGate":
            obj.location = xyz((.39, .18, -1.26))
        elif obj.name.startswith("Comet"):
            i = int(obj.name[-1])-1
            obj.location = xyz([(-2.42, .6, -1.75), (1.79, -.99, -1.05), (-1.32, -1.51, -.5)][i])
            obj.scale = (.29, .43, .31)
    SCENE.world = bpy.data.worlds.new("Polar night")
    SCENE.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.006, .016, .049, 1)
    SCENE.view_settings.view_transform = "AgX"
    SCENE.view_settings.look = "AgX - Medium High Contrast"
    target = xyz((.08, .33, -.39))
    for p, power, color in [((-3, 5, 3), 365, (1, .85, .7)),
                            ((3, 2, -3), 720, (.34, .72, 1)), ((2, -2, 3), 115, (.48, .64, 1))]:
        bpy.ops.object.light_add(type="AREA", location=xyz(p))
        lamp = bpy.context.object
        lamp.data.energy = power
        lamp.data.color = color
        lamp.data.size = 3.5
        lamp.rotation_euler = (target-lamp.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add(location=xyz((2.28, 1.88, 5.24)))
    cam = bpy.context.object
    cam.rotation_euler = (target-cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 42
    SCENE.camera = cam
    SCENE.render.engine = "CYCLES"
    SCENE.cycles.samples = 6
    SCENE.cycles.use_denoising = True
    SCENE.render.resolution_x, SCENE.render.resolution_y = 1200, 900
    SCENE.render.resolution_percentage = 100
    SCENE.render.filepath = path
    bpy.ops.render.render(write_still=True)


ship()
gate()
halo()
for variant in range(3):
    comet(variant)
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                          export_animations=False, export_cameras=False, export_lights=False)
if "--" in sys.argv:
    preview(sys.argv[sys.argv.index("--")+1])

