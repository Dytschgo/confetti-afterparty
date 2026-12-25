"""Twins | Blender 5.3 --background --factory-startup --python minigame_orbital_twins.py
Append -- --proof to render a contact view in the OS temp directory.
All drawing coordinates are Y-up, +Z towards the player, measured in trial units.
"""
import math
import sys
import tempfile
from math import cos, sin, tau
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

OUT = Path(__file__).resolve().parents[2] / "assets/props/minigames/orbital_twins.glb"
STARS = [("Blue", -1.72, .85, .86, .32), ("Amber", 1.68, -.8, .71, -.45)]
LAUNCH = (-5.1, -1.68, -11)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def xyz(x, y, z):
    return (x, -z, y)


def material(name, rgb, metallic=.65, rough=.29, light=.24):
    m = bpy.data.materials.new(name)
    m.use_backface_culling = True
    surface = m.node_tree.nodes.get("Principled BSDF")
    color = tuple((i / 255) ** 2.2 for i in bytes.fromhex(rgb)) + (1,)
    surface.inputs["Base Color"].default_value = color
    surface.inputs["Metallic"].default_value = metallic
    surface.inputs["Roughness"].default_value = rough
    surface.inputs["Emission Color"].default_value = color
    surface.inputs["Emission Strength"].default_value = light
    return m


gold = material("Burnished orichalcum", "ec9c42", .72, .3, .48)
edge = material("Champagne bevel", "ffdf87", .65, .23, .72)
ink = material("Midnight enamel", "162444", .35, .24, .36)
sea = material("Peacock lacquer", "137780", .36, .27, .47)
ice = material("Glacier glass", "4ce9f7", .14, .17, 1.15)
fire = material("Apricot glass", "ff9327", .14, .17, 1.22)
white = material("Starlight opal", "fff6d3", .08, .18, 1.65)
azure = material("Deep sapphire", "246bdd", .21, .21, .82)


def plasma(name, warm):
    """Bake a seam-free, warped 3D field into a packed emission map."""
    w, h = 768, 384
    u = (np.arange(w) + .5) * tau / w
    v = ((np.arange(h) + .5) / h - .5)[:, None] * math.pi
    x, y, z = np.cos(u)*np.cos(v), np.sin(u)*np.cos(v), np.sin(v)
    rng = np.random.default_rng(1203 if warm else 905)
    lattice = rng.random((64, 64, 64))

    def noise(a, b, c):
        i, j, k = [np.floor(d).astype(int) for d in (a, b, c)]
        p, q, r = [(d - t)**2 * (3 - 2*(d - t))
                   for d, t in ((a, i), (b, j), (c, k))]
        return sum(lattice[(i+di) % 64, (j+dj) % 64, (k+dk) % 64] * s*t*f
                   for di, s in enumerate((1-p, p)) for dj, t in enumerate((1-q, q))
                   for dk, f in enumerate((1-r, r)))

    flow = noise(3*x, 3*y, 3*z)
    phase = 1.8*flow + .7*z + .31*noise(9*y, 9*z, 9*x)
    a, b = x*np.cos(phase) - y*np.sin(phase), y*np.cos(phase) + x*np.sin(phase)
    c = z + .17*flow
    clouds = noise(6*a, 6*b, 8*c)
    wisps = noise(19*a, 19*b, 24*c + 2*clouds)
    grain = noise(71*x, 71*y, 71*z)
    arcs = np.exp(-32*np.abs(clouds + .19*wisps + .07*grain - .62))
    heat = .42*flow + .38*clouds + .33*wisps + .24*grain + .27*arcs - .17
    palette = (["801329", "dd3712", "ff7d16", "ffc344", "fff4ac", "fffde9"] if warm else
               ["161262", "2032ac", "147ce6", "58cbff", "bcfaff", "ffffff"])
    colors = np.array([list(bytes.fromhex(s)) for s in palette]) / 255
    buffer = np.ones((h, w, 4), dtype=np.float32)
    for channel in range(3):
        buffer[:, :, channel] = np.interp(heat, [.06, .27, .42, .57, .72, .88],
                                          colors[:, channel]) ** 2.2
    image = bpy.data.images.new(name + "Plasma", width=w, height=h, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(buffer.ravel())
    image.pack()
    m = material(name + " photosphere", "ffffff", .02, .82, .96)
    graph = m.node_tree
    tex = graph.nodes.new("ShaderNodeTexImage")
    tex.image = image
    surface = graph.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = (.045, .055, .075, 1)
    graph.links.new(tex.outputs["Color"], surface.inputs["Emission Color"])
    return m


class Part:
    """Batch the entire moving assembly in one mesh, retaining its local pivot."""
    def __init__(self):
        self.verts, self.faces, self.slots, self.ids = [], [], [], []

    def face(self, finish, indices):
        if finish not in self.slots:
            self.slots.append(finish)
        self.ids.append(self.slots.index(finish))
        self.faces.append(indices)

    def lathe(self, profile, n=96, barrel=False, center=(0, 0, 0)):
        # Closed cross section ordered counterclockwise in radial/axial space.
        start = len(self.verts)
        cx, cy, cz = center
        for radius, depth, _ in profile:
            for i in range(n):
                x, y = radius*cos(tau*i/n), radius*sin(tau*i/n)
                u, v, w = (depth, x, y) if barrel else (x, y, depth)
                self.verts.append((cx+u, cy+v, cz+w))
        for j, (_, _, finish) in enumerate(profile):
            a, b = start+j*n, start+((j+1) % len(profile))*n
            for i in range(n):
                k = (i+1) % n
                self.face(finish, (a+i, a+k, b+k, b+i))

    def band(self, r, w, z, h, finish, n=96, barrel=False):
        lo, hi = r-w/2, r+w/2
        self.lathe([(lo, z-h/2, finish), (hi, z-h/2, finish),
                    (hi, z+h/2, finish), (lo, z+h/2, finish)], n, barrel)

    def plaque(self, outline, z, height, finish, angle=0, bevel=.75, crown=None):
        # Raised, tapered metal settings or pointed-cut stone facets.
        start = len(self.verts)
        n = len(outline)
        cx, cy = (sum(vals)/n for vals in zip(*outline))
        for scale, dz in ((1, z), (bevel, z+height)):
            for a, b in outline:
                x, y = cx+(a-cx)*scale, cy+(b-cy)*scale
                self.verts.append((x*cos(angle)-y*sin(angle), x*sin(angle)+y*cos(angle), dz))
        self.face(finish, tuple(reversed(range(start, start+n))))
        for i in range(n):
            a, b = start+i, start+(i+1) % n
            self.face(finish, (a, b, b+n, a+n))
        self.face(crown or finish, tuple(range(start+n, start+2*n)))

    def jewel(self, a, r, length, width, z, h, color, crown=None):
        self.plaque([(r-length/2, 0), (r, -width/2), (r+length/2, 0), (r, width/2)],
                    z, h, color, a, .42, crown)

    def ticks(self, count, r, width, length, z, color, division):
        for i in range(count):
            w = width*(1.8 if i % division == 0 else 1)
            l = length*(1.65 if i % division == 0 else 1)
            self.plaque([(r-l/2, -w), (r+l/2, -w), (r+l/2, w), (r-l/2, w)],
                        z, .005, color, i*tau/count)

    def build(self, name, position, size=1):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([(x*size, -z*size, y*size) for x, y, z in self.verts], [], self.faces)
        assert not mesh.validate(), name
        for m in self.slots:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", np.asarray(self.ids, dtype=np.int32))
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        obj.location = xyz(*position)
        return obj


def star(name, x, y, r, roll):
    at = (x, y, -11)
    warm = name == "Amber"
    glass = fire if warm else ice
    bpy.ops.mesh.primitive_uv_sphere_add(segments=112, ring_count=64, radius=r, location=xyz(*at))
    body = bpy.context.object
    body.name = body.data.name = name + "Star"
    for vertex in body.data.vertices:
        u, v, w = vertex.co / r
        ridge = sin(21*u+3*sin(7*v)) * sin(19*w+5*v) + .48*sin(48*v+12*u)*cos(32*w)
        vertex.co *= .995 + .0032*ridge
    body.data.materials.append(plasma(name, warm))
    for face in body.data.polygons:
        face.use_smooth = True

    # Recessed enamel chapter ring, beaded lip, engraved divisions, four hour stones.
    p = Part()
    p.lathe([(1.481, -.014, gold), (1.578, -.014, edge), (1.586, 0, gold),
             (1.578, .021, edge), (1.563, .021, gold), (1.557, .012, ink),
             (1.503, .012, gold), (1.498, .021, edge), (1.482, .021, gold)], 144)
    p.band(1.53, .029, -.016, .008, glass, 144)
    p.ticks(120, 1.53, .0065, .027, .0115, edge, 5)
    for i in range(12):
        a = i*tau/12
        p.jewel(a, 1.53, .145, .089, .018, .021, gold, edge)
        p.jewel(a, 1.53, .09, .061, .037, .026, glass, white if not i % 3 else glass)
    inner = p.build(name + "Equator", at, r)
    p = Part()
    p.band(1.68, .037, 0, .026, gold, 144)
    p.band(1.68, .015, .014, .008, glass, 144)
    for i in range(24):
        a = i*tau/24
        p.jewel(a, 1.68, .086, .051, -.012, .04, edge)
        if i % 6 == 0:
            p.jewel(a, 1.73, .145, .097, .009, .044, gold, glass)
            for side in (-1, 1):
                p.jewel(a+.062*side, 1.695, .089, .03, .01, .031, edge)
    outer = p.build(name + "Meridian", at, r)
    for obj, tilt in ((inner, 1.25), (outer, 1.12)):
        obj.rotation_euler = (Matrix.Rotation(-roll, 3, 'Y') @ Matrix.Rotation(tilt, 3, 'X')).to_euler()
    assert max(v.co.length for v in inner.data.vertices) < min(v.co.length for v in outer.data.vertices)


def launcher():
    # A scalloped compass foot behind the slewing head.
    p = Part()
    p.lathe([(.065, -.111, gold), (.351, -.111, gold), (.385, -.063, edge),
             (.374, -.032, gold), (.352, -.013, ink), (.271, -.013, edge),
             (.25, .005, sea), (.18, .005, ink), (.127, -.028, gold)], 80)
    p.band(.36, .012, -.009, .022, edge)
    p.band(.25, .017, .004, .014, ice)
    p.ticks(64, .309, .005, .04, -.014, edge, 4)
    for i in range(8):
        a = i*tau/8
        p.jewel(a, .36, .18, .106, -.033, .061, gold, edge)
        p.jewel(a, .38, .085, .063, .014, .038, ice)
    p.plaque([(-.29, -.636), (.29, -.636), (.137, -.28), (-.137, -.28)],
             -.136, .084, gold, bevel=.91, crown=ink)
    for i in range(3):
        y = -.63 + i*.066
        w = .343 - i*.045
        p.plaque([(-w, y), (w, y), (w-.033, y+.055), (-w+.033, y+.055)],
                 -.072, .063, gold, bevel=.89, crown=edge if i != 1 else sea)
    p.jewel(-tau/4, .466, .18, .078, -.041, .091, ice, white)
    p.build("LauncherPedestal", LAUNCH)

    # Hollow flared muzzle. The front lip is behind even the longest tail facet.
    p = Part()
    p.lathe([(.033, -.934, edge), (.132, -.853, gold), (.177, -.776, ink),
             (.154, -.693, sea), (.119, -.501, gold), (.176, -.39, edge),
             (.18, -.333, gold), (.156, -.306, ink), (.109, -.306, ink),
             (.084, -.803, gold)], 32, True)
    for x, r, w, finish in [(-.821, .158, .041, edge), (-.768, .178, .035, gold),
                            (-.709, .166, .022, edge), (-.54, .143, .037, edge),
                            (-.457, .151, .021, ice), (-.403, .18, .039, gold),
                            (-.35, .187, .02, ice), (-.321, .177, .022, edge)]:
        p.band(r, .019, x, w, finish, 32, True)
    for i in range(10):
        t = i*tau/10
        p.lathe([(.006, -.728, gold), (.02, -.697, ice), (.014, -.524, edge),
                 (.005, -.503, gold)], 8, True, (0, .14*cos(t), .14*sin(t)))
    p.jewel(math.pi, .899, .228, .16, -.054, .142, ice, white)
    for side in (1, -1):
        # Two swept ribs frame an open flight channel. Their nearest edge is .132.
        def rib(points, z, h, metal, top):
            pts = [(x, side*y) for x, y in points]
            p.plaque(pts[::side], z, h, metal, bevel=.81, crown=top)
        rib([(-.74, .147), (-.33, .132), (-.055, .145), (.036, .176),
             (-.302, .259), (-.6, .216)], -.073, .137, gold, edge)
        rib([(-.57, .178), (-.147, .17), (-.296, .229)], .058, .029, sea, ice)
        rib([(-.81, .108), (-.584, .172), (-.878, .269)], -.039, .085, gold, sea)
    p.jewel(0, -.405, .141, .089, .154, .037, gold, edge)
    p.build("LauncherTurret", LAUNCH)

    p = Part()
    # A cut pear head around the simulation origin. The roll axis is local +X.
    sections = [(-.106, .028), (-.058, .076), (.004, .094), (.061, .073), (.119, .003)]
    for j, (x, radius) in enumerate(sections):
        for i in range(10):
            a = (i+.5*(j % 2))*tau/10
            p.verts.append((x, radius*cos(a), radius*sin(a)))
        if j:
            for i in range(10):
                a, b = (j-1)*10+i, (j-1)*10+(i+1) % 10
                p.face((azure, ice, white, white)[j-1], (a, b, b+10))
                p.face((ice, white, white, ice)[j-1], (a, b+10, a+10))
    p.face(ice, tuple(reversed(range(10))))
    p.face(white, tuple(range(40, 50)))
    p.band(.072, .014, -.065, .017, edge, 20, True)
    p.jewel(math.pi, .17, .22, .059, -.023, .056, ice, white)
    for s in (-1, 1):
        p.plaque([(-.237, .103*s), (-.101, .026*s), (-.048, .053*s),
                  (-.132, .092*s)][::s], -.017, .042, azure, bevel=.61, crown=ice)
    comet = p.build("Comet", LAUNCH)
    assert min(v.co.x for v in comet.data.vertices) > -.306
    assert max(abs(v.co.z) for v in comet.data.vertices) < .132


def beacons():
    p = Part()
    # Fixed 0.52 aperture and stepped four-point compass rose.
    p.lathe([(.49, -.049, gold), (.569, -.049, gold), (.58, -.015, edge),
             (.572, .021, ink), (.55, .024, gold), (.538, .038, fire),
             (.502, .038, edge), (.49, .021, gold)])
    p.band(.52, .016, .041, .009, white)
    p.band(.674, .021, -.01, .029, edge)
    for i in range(8):
        a = i*tau/8
        if i % 2:
            p.jewel(a, .667, .21, .089, -.04, .083, gold, edge)
            p.jewel(a, .684, .096, .056, .028, .036, fire, white)
            continue
        p.plaque([(.55, -.057), (.681, -.107), (.89, 0), (.681, .107), (.55, .057)],
                 -.04, .075, gold, a, .84, ink)
        p.jewel(a, .713, .293, .122, .035, .035, edge, gold)
        p.jewel(a, .709, .193, .077, .067, .038, fire, white)
        for s in (-1, 1):
            for j in range(3):
                p.jewel(a+s*(.167+j*.073), .69-j*.018, .19-j*.031, .045,
                        -.013, .05, gold, edge)
    frame = p.build("UpperBeacon", (5.1, 1.68, -11))
    p = Part()
    p.band(.621, .059, -.079, .023, ink)
    p.band(.64, .018, -.064, .013, edge)
    p.ticks(72, .613, .005, .023, -.069, edge, 6)
    for i in range(12):
        p.jewel(i*tau/12, .618, .067, .06, -.068, .016, fire, white)
    dial = p.build("UpperDial", (5.1, 1.68, -11))
    p = Part()
    p.band(.71, .016, .146, .012, ice)
    for i in range(12):
        p.jewel(i*tau/12, .736, .114 if not i % 3 else .23, .034, .155, .019, white)
    pulse = p.build("UpperPulse", (5.1, 1.68, -11))
    for o in (frame, dial, pulse):
        lower = o.copy()
        lower.name = o.name.replace("Upper", "Lower")
        lower.location = xyz(5.1, -1.68, -11)
        scene.collection.objects.link(lower)


for definition in STARS:
    star(*definition)
launcher()
beacons()
# Uniform scales about the camera preserve perspective, including the player's
# exact shot and hit coordinates. Keep player pieces clear of the most forward
# ring (z <= -9.44), even when the preview skirts a star or crosses a beacon.
def layer(name, factor, objects):
    pivot = bpy.data.objects.new(name, None)
    scene.collection.objects.link(pivot)
    pivot.scale = (factor,) * 3
    for obj in objects:
        obj.parent = pivot


layer("Mount", .894, [bpy.data.objects["LauncherPedestal"]])
layer("Aim", .859, [bpy.data.objects["LauncherTurret"]])
layer("Gates", .872, [o for o in scene.objects if o.name.startswith(("Upper", "Lower"))])
layer("Flight", .8, [bpy.data.objects["Comet"]])
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', export_yup=True,
                          export_animations=False, export_cameras=False, export_lights=False,
                          export_image_format='AUTO', export_tangents=False)


def proof():
    # Check the exported scene in isolation, including the embedded plasma maps.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(OUT))
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 5
    sc.cycles.use_denoising = True
    sc.world = bpy.data.worlds.new("Midnight")
    sc.world.color = (.009, .012, .04)
    sc.view_settings.view_transform = "Khronos PBR Neutral"
    for pos, watts, color in [((-3, 5, -5), 480, (1, .83, .56)),
                              ((5, -1, -7), 235, (.32, .61, 1))]:
        bpy.ops.object.light_add(type="AREA", location=xyz(*pos))
        lamp = bpy.context.object
        lamp.rotation_euler = (Vector(xyz(0, 0, -11))-lamp.location).to_track_quat('-Z', 'Y').to_euler()
        lamp.data.energy, lamp.data.size, lamp.data.color = watts, 5, color
    bpy.ops.object.camera_add(location=(0, 0, 0), rotation=(math.pi/2, 0, 0))
    sc.camera = bpy.context.object
    sc.camera.data.angle = 2*math.atan(6.65/11)
    sc.render.resolution_x, sc.render.resolution_y = 2200, 990
    sc.render.resolution_percentage = 100
    sc.render.filepath = str(Path(tempfile.gettempdir()) / "orbital_twins_proof.png")
    bpy.data.objects["UpperPulse"].hide_render = True
    bpy.ops.render.render(write_still=True)


if "--proof" in sys.argv:
    proof()

