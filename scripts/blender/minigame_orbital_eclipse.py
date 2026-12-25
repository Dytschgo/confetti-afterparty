"""Eclipse astrolabe. Run in Blender 5.3 with --background --python this_file.py.

Append -- --proof to render the exported GLB back through the 45 degree camera.
Coordinates in the builder are Godot metres (+Y up, +Z towards the viewer).
The pavilion and isolated arcade have different lights, so the jeweller's
highlights and the relief shading are baked into linear vertex colours.
"""
import json
import struct
import sys
import tempfile
from functools import lru_cache
from math import cos, sin, tau, exp, hypot, sqrt, radians
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector, noise
from mathutils.geometry import delaunay_2d_cdt

OUT = Path(__file__).resolve().parents[2] / "assets/props/minigames/orbital_eclipse.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)


@lru_cache(None)
def rgb(code):
    return Vector(tuple((b / 255.0) ** 2.2 for b in bytes.fromhex(code)))


def clamp(x):
    return max(0.0, min(1.0, x))


def polar(r, a, z):
    return r * cos(a), r * sin(a), z


def local(point):
    x, y, z = point
    return x, -z, y


def enamel():
    mat = bpy.data.materials.new("EclipseEnamel")
    tree = mat.node_tree
    color = tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name = "Enamel"
    tree.links.new(color.outputs[0], tree.nodes["Material Output"].inputs["Surface"])
    return mat


FINISH = enamel()


class Part:
    """One draw surface per independently moving part, including its inlays."""
    def __init__(self):
        self.xyz, self.colors, self.faces = [], [], []

    def vert(self, pos, color):
        self.xyz.append(local(pos))
        self.colors.append((*color, 1.0))
        return len(self.xyz) - 1

    def join(self, a, b, cyclic=True):
        for i in range(0 if cyclic else 1, len(a)):
            self.faces.append((a[i-1], b[i-1], b[i], a[i]))

    def turn(self, profile, n, shine=0.0):
        # Revolve a radial profile, moving outwards from the axis.
        prev = None
        for r, z, color in profile:
            row = []
            for i in range(n):
                a = tau * i / n
                light = 1.0 - shine * (0.46 + 0.32*cos(2*a-1.4) + 0.21*sin(5*a))
                row.append(self.vert(polar(r, a, z), rgb(color) * light))
            if prev is not None:
                self.join(prev, row)
            prev = row

    def facet(self, a, r, z, outline, color, edge, height, bevel=0.75):
        """Cut and bevel a CCW polygon expressed in radial and tangent axes."""
        def row(scale, depth, ink):
            return [self.vert(((r+x*scale)*cos(a)-y*scale*sin(a),
                               (r+x*scale)*sin(a)+y*scale*cos(a), depth), ink)
                    for x, y in outline]
        foot = row(1.0, z, rgb(edge))
        top = row(bevel, z+height, rgb(color))
        self.join(top, foot)
        self.faces.append(top)

    def emit(self, name, pos=(0, 0, 0), parent=None):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.xyz, [], self.faces)
        assert not mesh.validate(), name
        mesh.polygons.foreach_set("use_smooth", [True]*len(mesh.polygons))
        col = mesh.color_attributes.new(name="Enamel", type="FLOAT_COLOR", domain="POINT")
        col.data.foreach_set("color", [c for paint in self.colors for c in paint])
        mesh.materials.append(FINISH)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = parent
        obj.location = local(pos)
        return obj


def diamond(x, y):
    return [(x, 0), (0, y), (-x, 0), (0, -y)]


def dial(label, r, z, count, angle):
    # Depth budget per ring is 0.015. Even the raised arrow ends below +0.007.
    band = Part()
    band.turn([(r+x, d, c) for x, d, c in [
        (-.071, -.005, "492322"), (-.071, .000, "ae5d28"),
        (-.062, .003, "fff3b2"), (-.047, .003, "f6aa49"),
        (-.042, .000, "6e3624"), (-.038, .000, "1b1825"),
        (.038, .000, "322033"), (.042, .000, "71341b"),
        (.048, .003, "fff2ad"), (.059, .003, "e9a048"),
        (.071, .000, "985024"), (.071, -.005, "472629")]], 288, .73)
    for i in range(count):
        a = (i+.5)*tau/count
        tooth = [(.028,-.047), (.028,.047), (-.018,.036), (-.028,.026),
                 (-.028,-.026), (-.018,-.036)]
        band.facet(a, r-.099, -.004, tooth, "edb361", "6a3020", .004, .64)
        band.facet(a, r-.10, .0002, diamond(.012,.023), "fff2aa","c87026",.001)
    for i in range(240):
        a = tau*i/240
        if not i:
            continue
        if i % 20 == 0:
            # A lozenge with a turquoise cabochon at each hour.
            band.facet(a, r, .0003, diamond(.048,.088), "ffd38a","9b4a25",.003)
            band.facet(a, r, .0035, diamond(.024,.045), "72ccd3","173143",.001)
        elif i % 5 == 0:
            band.facet(a, r, .0003, diamond(.037,.028), "ffe6a2","c06a26",.002)
        else:
            length = .045 if i % 2 == 0 else .026
            band.facet(a, r+.035-length/2, .0003,
                       [(x*length/2,y*.006) for x,y in ((1,-1),(1,1),(-1,1),(-1,-1))],
                       "f9c476","be763a",.0009)
    band.facet(0, r, .0035, diamond(.110,.105), "9e4822","ffc467",.001)
    pivot = band.emit(label+"Ring", (0,0,z))
    pointer = Part()
    pointer.facet(0, r, .005, [(.095,0), (.012,.04), (-.095,.04),
                              (-.071,0), (-.095,-.04), (.012,-.04)],
                  "fff9c5","ff9f14",.0015)
    pointer.emit(label+"Pointer", parent=pivot)

    # The lock pivots separately. Its two wings bracket the 0.14 rad tolerance.
    lock = Part()
    for side in (-1, 1):
        for i in range(3):
            a = side*(.061+.029*i)
            lock.facet(a, r+.13, 0, diamond(.028+.006*i,.040),
                       "ffcb7d","7b381e",.002)
        lock.facet(side*.14, r+.13, 0, diamond(.060,.018), "fff2bd","d38a38",.003)
    lock.facet(0, r+.13, 0, diamond(.093,.122), "143448","ffcc73",.003,.82)
    anchor = lock.emit(label+"Lock", (0,0,z+.032))
    anchor.rotation_euler.y = -angle
    gem = Part()
    gem.facet(0, r+.13, .004, diamond(.074,.074), "ddfffa","22efce",.003,.45)
    gem.emit(label+"Gem", parent=anchor)


def stone(x, y, k):
    return noise.noise((x*k, y*k, 3.214), noise_basis='PERLIN_NEW')


def disc(part, radius, count, slices, sample):
    # Vary angular density to avoid subpixel slivers at the pole.
    pole = part.vert(*sample(0,0,0))
    prev = []
    for j in range(1, count+1):
        t = j / count
        n = slices // (4 if t < .25 else 2 if t < .5 else 1)
        row = [part.vert(*sample(*polar(radius*t, tau*i/n, t))) for i in range(n)]
        if not prev:
            part.faces.extend((pole,row[i-1],row[i]) for i in range(n))
        elif len(prev) == n:
            part.join(prev, row)
        else:
            for i in range(len(prev)):
                part.faces.extend([(prev[i-1],row[2*i-2],row[2*i-1]),
                                   (prev[i-1],row[2*i-1],prev[i]),
                                   (prev[i],row[2*i-1],row[2*i])])
        prev = row


def sun():
    def photosphere(x, y, t):
        flux = stone(x,y,1.75)
        plume = stone(x+.18*flux,y+.13*flux,5.5)
        grain = stone(x,y,18)
        heat = .92-.60*t*t+.38*flux+.34*plume+.24*grain
        base = rgb("e52d08").lerp(rgb("ffac0d"),clamp(heat*1.8))
        color = base.lerp(rgb("fffaac"),clamp((heat-.52)*1.55))
        return (x,y,.164+(.13+.030*heat)*(1-t*t)), color

    body = Part()
    disc(body,2.31,96,256,photosphere)
    body.turn([(2.31,.164,"ff8b12"),(2.33,.166,"fff9bc"),(2.36,.158,"ffda50"),
               (2.38,.146,"ff7617"),(2.38,.130,"d3310c")],256)
    pivot = body.emit("SunDisc",(0,0,-12))
    corona = Part()
    for i in range(72):
        a = tau*i/72
        # Each flame has a crease dividing the hot and cool facets.
        height = (.72,.25,.43,.29,.55,.23)[i%6]
        prev = None
        for j in range(10):
            t = j/10
            r = 2.38 + height*t
            theta = a + .065*t*t + .023*sin(tau*t)*height
            w = .042*(1-t)**1.18
            row = [corona.vert(polar(r,theta+w*side,.130+.036*(1-abs(side))*(1-t)),
                               rgb(c).lerp(rgb("ff4411"),t*t))
                   for side,c in ((-1,"f65512"),(0,"fff291"),(1,"ffb814"))]
            if prev:
                corona.join(prev,row,False)
            prev = row
        tip = corona.vert(polar(2.38+height,a+.065,.130),rgb("ff781a"))
        corona.faces.extend([(prev[0],tip,prev[1]),(prev[1],tip,prev[2])])
    corona.emit("SolarCorona",parent=pivot)


def moon():
    rng = Random(811)
    # Put the principal basins at the longitudes of the original regolith.
    basins = [(-.40,.28,.175),(.35,-.45,.127),(-.71,-.36,.09),(.41,.66,.077),
              (-.19,.18,.058),(.16,-.53,.045),(-.81,.43,.073),(.60,.16,.14),
              (-.08,-.61,.095),(.17,.30,.082),(-.19,.75,.11)]
    for _ in range(65):
        x, y, r = rng.uniform(-1,1),rng.uniform(-1,1),rng.uniform(.024,.065)
        if hypot(x,y)+r < .91 and all(hypot(x-u,y-v)>1.12*(r+s) for u,v,s in basins):
            basins.append((x,y,r))

    def surface(x,y,t):
        u,v = x/1.51,y/1.51
        grit = stone(u,v,38)
        dust = stone(u,v,11)
        maria = stone(u,v,3.5)
        h, shade = 0, 0
        for cx,cy,r in basins:
            dx,dy = (u-cx)/r,(v-cy)/r
            d = hypot(dx,dy)+grit*.045
            if d > 1.6:
                continue
            lip = exp(-((d-1)/.155)**2)
            bowl = clamp((.98-d)*2.6)
            peak = exp(-(d/.19)**2)
            h += r*(.05*lip-.12*bowl+.049*peak)
            slope = (.70*dy-.71*dx)
            shade += .35*lip-.15*bowl+.21*peak+slope*(.48*lip-.48*bowl)
        face = clamp(.34-.17*u+.15*v+.29*maria+.16*dust+.10*grit+shade)
        color = rgb("090a1d").lerp(rgb("5d7291"),face*face)
        color = color.lerp(rgb("daeaff"), clamp((face-.75)*2.8))
        color = color.lerp(rgb("94c8ff"),clamp((t**14)*(.5-.32*u+.21*v)))
        z = .005+(.039+.004*dust+.003*grit)*(1-t*t)+h
        return (x,y,z), color

    rock = Part()
    # Place concentric samples on each lip and central peak. A uniform polar
    # grid undersamples the outer basins and wastes triangles at the pole.
    points = [Vector(polar(1,tau*i/288,0)[:2]) for i in range(288)]
    for j in range(-63,64):
        for i in range(-63,64):
            p = Vector(((i+rng.uniform(-.24,.24))/64,(j+rng.uniform(-.24,.24))/64))
            if p.length < .987 and all(hypot(p.x-x,p.y-y)>1.28*r for x,y,r in basins):
                points.append(p)
    for x,y,r in basins:
        points.append(Vector((x,y)))
        for f in (.20,.54,.71,.84,.92,1.0,1.10,1.24):
            n = max(10,round((16+260*r)*min(1,f*1.4)))
            for i in range(n):
                a = tau*i/n
                point = Vector((x+cos(a)*r*f,y+sin(a)*r*f))
                if point.length < .99:
                    points.append(point)
    verts, _, faces, *_ = delaunay_2d_cdt(points,[],[],0,.0001,False)
    for p in verts:
        rock.vert(*surface(1.51*p.x,1.51*p.y,p.length))
    rock.faces.extend(faces)
    rock.turn([(1.51,.005,"9eb3cc"),(1.518,.012,"ebf8ff"),(1.53,.013,"7c90ab"),
               (1.54,.010,"ffffff"),(1.55,0,"adc6db"),(1.55,-.038,"354766")],288,.67)
    rock.emit("MoonDisc",(-2.72,.79,-7.2))


def flare():
    # The pulse travels down -X. The bow and two open return arcs fit inside
    # the 0.46 collision radius, with the brightest point at the trial centre.
    pulse = Part()
    for i, (r, span, offset, w) in enumerate([(.41,1.79,0,.042),(.31,2.46,.31,.036),
                                             (.22,2.71,-.52,.039)]):
        prev = None
        for j in range(65):
            t = j/64
            a = tau/2 + offset + span*(2*t-1)
            width = w*(.05+.95*sin(t*tau/2))
            row = [pulse.vert(polar(r+side*width,a,.012+.009*(1-abs(side))),
                              rgb(color)) for side,color in
                   ((-1,"ff510b"),(0,"fffccb"),(1,"ff3308"))]
            if prev:
                pulse.join(row,prev,False)
            prev = row
    pulse.facet(0,0,.022,diamond(.17,.14),"fff9c7","ff6014",.013,.47)
    pulse.facet(0,0,.036,diamond(.083,.164),"ffffff","ffcc36",.006,.52)
    pulse.emit("SolarFlare",(3.2,0,-7.1))


def verify():
    # Verify the actual exported nodes and buffer bounds after Y-up conversion.
    data = OUT.read_bytes()
    magic, version, size, length, kind = struct.unpack_from("<4sIII4s",data)
    assert (magic,version,size,kind) == (b"glTF",2,len(data),b"JSON")
    doc = json.loads(data[20:20+length])
    nodes = {node["name"]:node for node in doc["nodes"]}
    bounds = {}
    triangles = 0
    radii = {}
    binary = 28+length
    for name, node in nodes.items():
        primitive, = doc["meshes"][node["mesh"]]["primitives"]
        attributes = primitive["attributes"]
        assert "COLOR_0" in attributes
        triangles += doc["accessors"][primitive["indices"]]["count"]//3
        positions = doc["accessors"][attributes["POSITION"]]
        bounds[name] = (positions["min"][2],positions["max"][2])
        view = doc["bufferViews"][positions["bufferView"]]
        offset = binary + view.get("byteOffset",0) + positions.get("byteOffset",0)
        assert positions["componentType"] == 5126
        radii[name] = [hypot(*struct.unpack_from("<ff",data,offset+i*view.get("byteStride",12)))
                       for i in range(positions["count"])]
    def layer(name, child=""):
        node = nodes[name]
        z = node["translation"][2]
        lo,hi = bounds[name]
        if child:
            assert doc["nodes"][node["children"][0]]["name"] == child
            lo,hi = min(lo,bounds[child][0]),max(hi,bounds[child][1])
        return z+lo,z+hi
    layers = [layer("SunDisc","SolarCorona"),layer("InnerRing","InnerPointer"),
              layer("OuterRing","OuterPointer"),layer("InnerLock","InnerGem"),
              layer("OuterLock","OuterGem"),layer("MoonDisc"),layer("SolarFlare")]
    gaps = [b[0]-a[1] for a,b in zip(layers,layers[1:])]
    assert min(gaps) > .003
    print("Eclipse GLB:",len(nodes),"nodes,",triangles,"triangles,",size,"bytes")
    print("Layer clearances:", [round(g,5) for g in gaps])
    # Account for camera parallax at maximum solar drift in both axes. Allow
    # every corona tip to face any tooth at the worst possible relative angle.
    corona_z = nodes["SunDisc"]["translation"][2] + bounds["SolarCorona"][1]
    factor = layers[1][0] / corona_z
    drift = hypot(.46,.30) * abs(factor/.6-1.0)
    clearance = min(radii["InnerRing"]) - factor*max(radii["SolarCorona"]) - drift
    print("Minimum projected corona clearance:",round(clearance,5))
    assert clearance > 0
    assert min(radii["OuterRing"]) > max(radii["InnerLock"])
    assert max(radii["SolarFlare"]) < .46
    for name,r in (("MoonDisc",1.55),("SunDisc",2.38)):
        assert abs(max(radii[name])-r) < .00001
    assert "KHR_materials_unlit" in doc["extensionsUsed"]


def proof():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(OUT))
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("Midnight")
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.003,.005,.021,1)
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 10
    scene.cycles.use_denoising = False
    scene.view_settings.view_transform = "Standard"
    bpy.ops.object.camera_add(location=(0,0,0),rotation=(tau/4,0,0))
    scene.camera = bpy.context.object
    scene.camera.data.sensor_fit = "VERTICAL"
    scene.camera.data.angle = radians(45)
    scene.render.resolution_x, scene.render.resolution_y = 1440,810
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.use_file_extension = True
    for pose in ("approach","totality"):
        if pose == "totality":
            bpy.data.objects["MoonDisc"].location = local((0,0,-7.2))
            bpy.data.objects["OuterRing"].rotation_euler.y = .44
            bpy.data.objects["InnerRing"].rotation_euler.y = -.44
            bpy.data.objects["SolarFlare"].location = local((0,0,-7.1))
        scene.render.filepath = str(Path(tempfile.gettempdir()) / ("orbital_eclipse_"+pose+".png"))
        bpy.ops.render.render(write_still=True)


sun()
moon()
dial("Inner",2.48,-8.5,96,.44)
dial("Outer",2.86,-8.485,112,-.44)
flare()
OUT.parent.mkdir(parents=True,exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT),export_format="GLB",export_yup=True,
                          export_vertex_color="ACTIVE",export_normals=True,
                          export_texcoords=False,export_animations=False)
verify()
if "--proof" in sys.argv:
    proof()
