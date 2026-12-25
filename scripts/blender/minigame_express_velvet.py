"""Build the Velvet Limited luggage puzzle. Blender 5.3 --background --python
scripts/blender/minigame_express_velvet.py [-- --render path/to/check.png].

One metre per Blender unit. +Y points to the hinge, +Z is up. The eight
bottom-centre pivots and their children are exported in the starting layout.
"""
import json
import sys
from contextlib import contextmanager
from math import cos, pi, sin, sqrt, tau
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/props/minigames/express_velvet.glb"
TRIAL = ROOT / "game/scale/activities/express/trials.gd"
DEFS = [json.loads(line.strip().rstrip(",")) for line in TRIAL.read_text(encoding="utf8").splitlines()
        if line.strip().startswith('{"tag":')]
CELL, DECK = 1.05, .20
assert len(DEFS) == 8
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def finish(name, hex_rgb, metal=0., rough=.48, glow=0.):
    rgb = [int(hex_rgb[i:i+2], 16) / 255 for i in (0, 2, 4)]
    rgba = tuple(((c+.055)/1.055)**2.4 if c > .04045 else c/12.92 for c in rgb) + (1.,)
    m = bpy.data.materials.new(name)
    m.diffuse_color = rgba
    p = m.node_tree.nodes.get("Principled BSDF").inputs
    p["Base Color"].default_value = rgba
    p["Metallic"].default_value = metal
    p["Roughness"].default_value = rough
    if glow:
        p["Emission Color"].default_value = rgba
        p["Emission Strength"].default_value = glow
    return m


gold = finish("Champagne gold", "ffcf70", .65, .25)
brass = finish("Burnished brass", "c58038", .62, .32)
bronze = finish("Oxidised brass", "72401e", .55)
walnut = finish("Black walnut", "502621", .06, .34)
veneer = finish("French polish", "84402a", .08, .30)
grain = finish("Ribbon mahogany", "a55431", .08, .35)
hide = finish("Espresso harness", "371a19")
saddle = finish("Saddle tan", "bc6332")
ink = finish("Midnight enamel", "101827", .16, .26)
velvet = finish("Port velvet", "80162f", 0, .85)
piping = finish("Silk cord", "de5660", .07)
merlot = finish("Oxblood", "510f23")
lining = finish("Petrol velour", "12404a", 0, .90)
felt = finish("Teal felt", "19505a", 0, .88)
ivory = finish("Bone", "ffe7b9", .04)
light = finish("Lit opaline", "ffca75", 0, .35, 1.8)
mint = finish("Jade signal", "63ffd2", .08, .28, .62)
red = finish("Vermilion Morocco", "d42537", .06, .32)
green = finish("Malachite", "087151", .10)
silk = finish("Celadon satin", "4ab697", .12, .27)
navy = finish("Royal blue", "234d9e")
teal = finish("Lagoon", "0b9b9d")
plum = finish("Damson leather", "8b366e")
lens = finish("Coated optics", "2b86bd", .4, .14)
ochre = finish("Amber pigskin", "dc8b29")
night = finish("Twilight", "203459", .1, .32, .22)

# Batch components per movable part. Coordinates are baked into the mesh
# except for the bottom pivot, so Godot never has to reconstruct rotations.
verts, faces, indices, smooth, slots = [], [], [], [], []
xf = Matrix.Identity(4)


@contextmanager
def at(x=0., y=0., z=0., rx=0., ry=0., rz=0.):
    global xf
    old = xf
    xf = old @ Matrix.Translation((x, y, z)) @ Euler((rx, ry, rz)).to_matrix().to_4x4()
    yield
    xf = old


def mesh(points, polys, mat, shade=False):
    offset = len(verts)
    verts.extend(xf @ Vector(v) for v in points)
    if mat not in slots:
        slots.append(mat)
    idx = slots.index(mat)
    for j, f in enumerate(polys):
        faces.append(tuple(offset+i for i in f))
        indices.append(idx)
        smooth.append(shade if isinstance(shade, bool) else shade[j])


def commit(name, loc=(0, 0, 0), parent=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    for m in slots:
        data.materials.append(m)
    data.polygons.foreach_set("material_index", indices)
    data.polygons.foreach_set("use_smooth", smooth)
    data.update()
    ob = bpy.data.objects.new(name, data)
    scene.collection.objects.link(ob)
    ob.parent = parent
    ob.location = loc
    for buffer in (verts, faces, indices, smooth, slots):
        buffer.clear()
    return ob


def oval(x, y, z, w, d, r, n=4):
    r = min(w*.499, d*.499, r)
    pts = []
    for k, (i, j) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for l in range(n+1):
            a = (k+l/n)*pi/2
            pts.append((x+i*(w/2-r)+r*cos(a), y+j*(d/2-r)+r*sin(a), z))
    return pts


def loft(rows, mat, caps=True, shade=True):
    n = len(rows[0])
    polys = [(i+j, i+(j+1)%n, i+(j+1)%n+n, i+j+n)
             for i in range(0, (len(rows)-1)*n, n) for j in range(n)]
    flags = [shade]*len(polys)
    if caps:
        polys.extend([tuple(reversed(range(n))), tuple(range((len(rows)-1)*n, len(rows)*n))])
        flags.extend([False, False])
    mesh([v for row in rows for v in row], polys, mat, flags)


def box(x, y, z, w, d, h, mat, r=.012, b=.005):
    r = min(r, w*.48, d*.48)
    b = min(b, r*.95, h*.48)
    profile = [(0, 0), (h, 0)]
    if b > .003:
        profile = [(0, b), (b, 0), (h-b, 0), (h, b)]
    loft([oval(x, y, z-h/2+dz, w-2*t, d-2*t, r-t, 3 if r > .025 else 1)
          for dz, t in profile], mat, shade=r > .02)


def turn(x, y, profile, mat, n=24, shade=True):
    loft([[(x+r*cos(tau*j/n), y+r*sin(tau*j/n), z) for j in range(n)]
          for z, r in profile], mat, shade=shade)


def disk(x, y, z, r, h, mat, n=24):
    turn(x, y, [(z-h/2, r), (z+h/2, r)], mat, n)


def cord(points, r, mat, loop=False, n=6):
    path = list(map(Vector, points))
    rows = []
    for i, p in enumerate(path):
        a = path[i-1] if loop or i else p
        b = path[(i+1)%len(path)] if loop or i+1 < len(path) else p
        t = (b-a).normalized()
        if not i:
            u = t.orthogonal().normalized()
        v = t.cross(u).normalized()
        u = v.cross(t).normalized()
        rows.append([p+r*(u*cos(tau*j/n)+v*sin(tau*j/n)) for j in range(n)])
    if loop:
        rows.append(rows[0])
    loft(rows, mat, not loop)


def trim(x, y, z, w, d, r, width, mat):
    cord(oval(x, y, z, w, d, r), width, mat, True)


def ring(x, y, z, r, width, mat, n=28):
    cord([(x+r*cos(tau*i/n), y+r*sin(tau*i/n), z) for i in range(n)], width, mat, True)


def text3d(value, size, mat, height=.008):
    font = bpy.data.curves.new("Type", "FONT")
    font.body = value
    font.align_x = font.align_y = 'CENTER'
    font.size, font.extrude, font.resolution_u = size, height/2, 4
    obj = bpy.data.objects.new("Type", font)
    scene.collection.objects.link(obj)
    ev = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    data = ev.to_mesh()
    mesh([v.co for v in data.vertices], [f.vertices[:] for f in data.polygons], mat)
    ev.to_mesh_clear()
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.curves.remove(font)


def star(x, y, z, r, mat):
    pts = [(x, y, z+.012)]
    for j in range(16):
        s = r*(.26 if j % 2 else .66 if j % 4 else 1.)
        pts.append((x+s*cos(j*pi/8), y+s*sin(j*pi/8), z))
    mesh(pts, [(0, j+1, (j+1)%16+1) for j in range(16)], mat)


def tuft(w, d, cols, rows, mat):
    # A continuous quilt surface with puckered diamond channels, sunk
    # buttons and raised welting. The local support plane is at z = 0.
    nx, ny = cols*8, rows*8
    points, quads = [], []
    for j in range(ny+1):
        for i in range(nx+1):
            x, y = i/nx-.5, j/ny-.5
            u, v = i/8, j/8
            loft_h = abs(sin(pi*(u+v)/2)*sin(pi*(u-v)/2))**.42
            edge = min(1, i/2, (nx-i)/2, j/2, (ny-j)/2)
            points.append((x*w, y*d, .009+edge*(.034+.091*loft_h)))
            k = j*(nx+1)+i
            if i and j:
                quads.append((k-nx-2, k-nx-1, k, k-1))
    mesh(points, quads, mat, True)
    for i in range(1, cols):
        for j in range(1, rows):
            if (i+j)%2 == 0:
                disk((i/cols-.5)*w, (j/rows-.5)*d, .056, .032, .028, gold, 10)
    trim(0, 0, .028, w, d, .045, .023, piping)


def lamp(x, y, z, s):
    def profile(p, m):
        turn(x, y, [(z+h*s, r*s) for h, r in p], m)
    profile([(0, .23), (.04, .26), (.09, .22), (.12, .13), (.15, .10),
             (.2, .13), (.31, .054), (.71, .043), (.74, .13), (.79, .13)], brass)
    for h, r in ((.06, .244), (.33, .07), (.62, .068), (.70, .13), (.74, .36), (1.13, .222)):
        ring(x, y, z+h*s, r*s, .018*s, gold)
    loft([[(x+s*(r+.022*(i%2))*cos(tau*i/48), y+s*(r+.022*(i%2))*sin(tau*i/48), z+h*s)
           for i in range(48)] for h, r in ((.74, .35), (1.13, .21))], light, shade=False)
    profile([(1.13, .147), (1.18, .07), (1.23, .06), (1.26, .02)], gold)


def cabin():
    box(0, -.9, -.22, 23, 13, .25, walnut)
    for i in range(-17, 18):
        x = i*.64
        box(x, -.75, -.058, .633, 12.64, .077, veneer if i%3 else walnut)
        for j in range(3):
            cord([(x+.16*(j-1)+.029*sin(k*.93+i*j), k*.6, -.018) for k in range(-10, 10)],
                 .006, grain if j == 0 else walnut, n=4)
    box(0, -.7, -.008, 8.12, 12.5, .016, merlot)
    for s in (-1, 1):
        for x in (3.62, 3.69, 3.96):
            box(x*s, -.7, .002, .021, 12.5, .004, brass, b=0)
        for j in range(-10, 11):
            star(3.83*s, j*.55, .003, .098, brass)
        for j in range(3):
            x, y = s*3.47, -3.88-.15*j
            cord([(x, -3.48, .003), (x, y+.22, .003), (x-s*.22, y, .003),
                  (s*(.72+.16*j), y, .003)], .011, brass, n=4)
        star(s*.5, -4.025, .004, .135, gold)
    commit("WalnutParquet")
    # Recessed blue transoms, pilasters and reeded gold moulding.
    with at(0, 5.28, 0, rx=pi/2):
        box(0, 1.66, 0, 22, 3.5, .26, walnut)
        for i in range(-4, 5):
            x = i*2.3
            box(x, 1.99, .148, 2.05, 2.55, .08, night, .33)
            for j in range(7):
                star(x+.254*(j-3), 2.19+.41*sin(j*7+i), .189, .034, light)
            for k in (0, .13):
                trim(x, 1.99, .205, 2.1-k, 2.6-k, .34, .034 if k == 0 else .013, gold)
            for s in (-1, 1):
                box(x+s*.65, 1.99, .201, .033, 2.4, .025, brass)
                cord([(x+s*.93, 2.19, .22), (x+s*.39, 2.9, .22),
                      (x+s*.39, 3.19, .22)], .019, gold)
            box(x, 2.81, .202, 1.97, .045, .05, gold)
            star(x, 3.02, .21, .145, gold)
            box(x+1.15, 1.75, .18, .21, 3.48, .18, veneer)
            for dx in (-.07, 0, .07):
                box(x+1.15+dx, 1.77, .28, .024, 3.38, .04, gold)
        for h in (.11, .62, 3.38):
            box(0, h, .21, 22, .085, .22, brass)
    commit("PullmanWindows")
    # Repeat every 2.3 m. The silhouette runs behind the gilded mullions.
    alpine = finish("Moonlit firs", "33728a", .06, .6, .42)
    with at(0, 5.28, 0, rx=pi/2):
        for i in range(-5, 7):
            for j, h in enumerate((1.32, .79, 1.6, 1.04, .58)):
                x = 2.3*i+.46*j
                for k in range(3):
                    r = .23-.044*k
                    y = .765+h*.215*k
                    z = .19+.001*j+.00024*k
                    mesh([(x-r, y, z), (x+r, y, z), (x, y+h*.57, z)],
                         [(0, 1, 2)], alpine)
    commit("PassingPines")
    for s in (-1, 1):
        with at(5.49*s, 3.13, 0, rz=-s*pi/2):
            box(0, 0, .26, 3.24, 1.97, .52, walnut, .14, .045)
            for h in (.08, .42):
                trim(0, 0, h, 3.24, 1.97, .15, .035, gold)
            box(0, 0, .61, 3.14, 1.9, .31, velvet, .16, .095)
            with at(0, -.10, .76):
                tuft(2.91, 1.51, 8, 4, velvet)
            with at(0, .79, 1.26, rx=1.41):
                box(0, 0, -.08, 3.32, 1.85, .25, walnut, .21, .07)
                trim(0, 0, .042, 3.22, 1.75, .19, .043, gold)
                box(0, 0, .061, 3.14, 1.65, .11, velvet, .15, .039)
                with at(z=.116):
                    tuft(2.97, 1.49, 8, 4, velvet)
            for x in (-1.55, 1.55):
                box(x, -.04, .83, .185, 1.87, .58, veneer, .082, .05)
                box(x, -.04, 1.14, .223, 1.92, .15, merlot, .102, .066)
                trim(x, -.04, 1.09, .22, 1.91, .09, .017, gold)
        commit("WestBanquette" if s < 0 else "EastBanquette")
    for x, y in ((-5.25, -.58), (5.28, -2.05)):
        turn(x, y, [(0, .57), (.09, .6), (.17, .46), (.22, .24), (.38, .13),
                    (.66, .13), (.73, .23), (.82, .35), (.9, .77)], brass)
        disk(x, y, .93, .83, .105, walnut, 48)
        disk(x, y, .99, .75, .03, veneer, 48)
        ring(x, y, 1, .79, .029, gold, 48)
        ring(x, y, 1.006, .64, .012, gold, 48)
        lamp(x, y, 1.005, 1.22)
    commit("ParlourLamps")


def trunk():
    box(0, 0, .083, 6.86, 6.86, .166, walnut, .19, .038)
    box(0, 0, .17, 6.35, 6.35, .044, lining, .045)
    for i in range(6):
        for j in range(6):
            x, y = (i-2.5)*CELL, (j-2.5)*CELL
            box(x, y, .187, 1.018, 1.018, .016, felt if (i+j)%2 else lining, .067)
            if j != 3:
                disk(x, y, .197, .041, .006, brass, 4)
            else:
                for dx in (-.27, .02):
                    cord([(x+dx, y-.13, .196), (x+dx+.137, y, .196),
                          (x+dx, y+.13, .196)], .004, mint)
    for i in range(1, 6):
        for j in range(6):
            a, b = (i-3)*CELL, (j-2.5)*CELL
            for x, y, w, d in ((a, b, .018, .991), (b, a, .991, .018)):
                box(x, y, .195, w, d, .009, brass, b=0)
        for j in range(1, 6):
            disk(a, (j-3)*CELL, .196, .037, .008, gold, 8)
    commit("VelvetGrid")

    # All rails sit outside the 6.30 m clear opening. Leave exactly one
    # cell in the east wall for the carriage doors and the transfer bridge.
    for x, y, angle, length in [(0, -3.314, 0, 6.84), (0, 3.314, pi, 6.84),
                                (-3.314, 0, -pi/2, 6.32), (3.314, 2.105, pi/2, 2.10),
                                (3.314, -1.58, pi/2, 3.15)]:
        with at(x, y, 0, rz=angle):
            box(0, 0, .273, length, .292, .48, veneer, .042, .017)
            box(0, .142, .303, length-.02, .036, .402, velvet)
            for h in (.067, .487):
                box(0, 0, h, length+.006, .324, .06, brass, .024)
            box(0, 0, .518, length-.025, .274, .034, walnut)
            for sy in (-.113, .113):
                box(0, sy, .536, length-.055, .022, .013, gold)
            count = round(length/.55)
            for i in range(count):
                dx = length*((i+.5)/count-.5)
                disk(dx, 0, .539, .031, .016, gold, 10)
                with at(dx, -.152, .28, rx=pi/2):
                    disk(0, 0, 0, .033, .016, gold, 10)
            for dx in (-length/2+.123, length/2-.123):
                box(dx, 0, .295, .245, .328, .497, brass, .03, .013)
                for sy in (-.089, .089):
                    disk(dx, sy, .549, .029, .019, gold, 10)
    for x in (-2.24, 2.24):
        box(x, -3.319, .308, .35, .314, .473, hide, .04)
        with at(x, -3.489, .285, rx=pi/2):
            box(0, 0, 0, .303, .399, .05, gold, .065)
            box(0, .02, .032, .197, .303, .046, brass, .05)
            disk(0, -.035, .06, .047, .02, ink)
            box(0, -.09, .062, .046, .093, .02, ink)
    cord([(-.72, -3.49, .27), (-.63, -3.72, .27), (-.49, -3.774, .27),
          (.49, -3.774, .27), (.63, -3.72, .27), (.72, -3.49, .27)], .061, gold)
    box(0, -3.77, .27, .986, .172, .164, hide, .081, .055)
    for x in (-.72, .72):
        box(x, -3.49, .27, .24, .14, .235, brass, .045, .022)
    commit("SteamerTrunk")

    for x in (-2.46, -.83, .83, 2.46):
        with at(x, 3.347, .57, ry=pi/2):
            disk(0, 0, 0, .072, .71, bronze)
            for i in range(-2, 3):
                disk(0, 0, i*.136, .094, .126, brass if i%2 else gold, 16)
    commit("HingeBarrels")
    with at(rx=1.278):
        box(0, .98, -.08, 6.82, 2., .206, veneer, .157, .047)
        trim(0, .98, .028, 6.72, 1.92, .127, .045, gold)
        box(0, .98, .033, 6.49, 1.70, .086, velvet, .14, .026)
        trim(0, .98, .082, 6.44, 1.65, .115, .027, brass)
        with at(0, .98, .077):
            tuft(6.3, 1.50, 16, 4, velvet)
        for s in (-1, 1):
            for j in range(7):
                end = 1.82-.19*abs(j-3)
                cord([(s*.14, .98, .229), (s*end, .98+(j-3)*.17, .229)], .017, gold)
            for y in (.27, 1.69):
                box(2.72*s, y, .226, .37, .095, .034, gold)
        disk(0, .98, .25, .584, .084, brass, 48)
        disk(0, .98, .299, .527, .029, ink, 48)
        ring(0, .98, .32, .486, .016, gold, 48)
        star(0, .98, .321, .419, gold)
        disk(0, .98, .345, .087, .026, mint)
    commit("QuiltedLid", (0, 3.37, .572))


def exit_port():
    # Two sliding leaves run in their own outer track. The platform and
    # bridge are flush with the felt. Only the far end has an upright hoop.
    for sign in (-1, 1):
        box(0, 0, .438, .098, .548, .464, brass, .032)
        box(0, 0, .681, .103, .476, .036, gold)
        box(0, 0, .706, .057, .39, .019, mint)
        commit("DoorNorth" if sign > 0 else "DoorSouth", (3.551, .525+sign*.48, 0))
    box(3.494, .525, .16, .261, 1.04, .08, brass)
    box(4.74, .525, .117, 2.28, 1.40, .122, brass, .121, .018)
    box(4.74, .525, .182, 2.192, 1.203, .032, velvet, .092)
    for s in (-1, 1):
        y = .525+.645*s
        box(4.75, y, .221, 2.185, .064, .12, gold)
        for x in (3.91, 5.626):
            with at(x, y, .092, rx=pi/2):
                disk(0, 0, 0, .092, .089, ink)
                disk(0, 0, 0, .059, .098, brass)
    cord([(5.819, -.08, .192), (5.819, -.08, .98), (5.819, .02, 1.09),
          (5.819, 1.03, 1.09), (5.819, 1.13, .98), (5.819, 1.13, .192)], .045, gold)
    for dx in (-.37, .0, .37):
        cord([(4.71+dx, .33, .187), (4.9+dx, .525, .187),
              (4.71+dx, .72, .187)], .013, mint)
    for x in (4.14, 5.34):
        disk(x, 1.17, .457, .035, .37, brass, 12)
        disk(x, 1.17, .3, .058, .04, gold, 12)
    with at(4.74, 1.27, .672):
        box(0, 0, 0, 1.56, .369, .07, brass, .113)
        box(0, 0, .038, 1.49, .328, .038, ink, .108)
        with at(z=.065):
            text3d("101   EXIT", .279, mint)
    commit("PorterTrolley")


def coat():
    # Folded body, overlapping lapels, piped cuffs and pearl buttons.
    box(0, 0, .069, .92, .737, .143, green, .146, .055)
    box(0, 0, .132, .894, .708, .091, silk, .129, .038)
    for sign in (-1, 1):
        with at(.306*sign, -.016, .195, rz=.20*sign):
            box(0, 0, 0, .21, .608, .097, green, .089, .034)
            box(0, -.226, .024, .218, .109, .082, silk, .043, .02)
            disk(0, -.226, .071, .024, .021, ivory)
        cord([(.156*sign, .314, .204), (.211*sign, .175, .204),
              (.037*sign, -.111, .204)], .039, green)
        cord([(.145*sign, .32, .238), (.20*sign, .178, .238),
              (.026*sign, -.105, .238)], .011, ivory)
    for j in range(3):
        disk(0, -.091-j*.092, .186, .023, .015, gold, 12)


def telescope():
    with at(0, 0, .151, ry=pi/2):
        turn(0, 0, [(-1.287, .068), (-1.25, .088), (-1.08, .086), (-1.06, .122),
                    (-.81, .121), (-.8, .15), (.99, .15), (1.04, .195), (1.27, .195)], gold)
        disk(0, 0, .017, .161, 1.544, hide)
        for x in (-1.245, -1.06, -.819, -.73, .739, .98, 1.24):
            disk(0, 0, x, .209 if x > .95 else .168 if x > -.9 else .124, .062, brass)
        for x in (-.66, .669):
            disk(0, 0, x, .17, .074, gold)
        disk(0, 0, 1.273, .167, .023, lens)
    for x in (-.93, .93):
        box(x, 0, .031, .18, .491, .089, saddle, .045)


def camera():
    box(0, 0, .096, .795, .554, .211, ink, .079, .031)
    for y in (-.237, .237):
        box(0, y, .123, .795, .085, .219, ivory, .035)
    for x in (-.299, .299):
        disk(x, .221, .253, .072, .065, brass, 16)
    box(-.22, .081, .227, .13, .092, .075, brass)
    box(-.22, .081, .267, .094, .062, .021, lens)
    turn(.037, -.019, [(.196, .219), (.243, .219), (.263, .171),
                        (.321, .182), (.366, .183)], bronze)
    for h, r in ((.24, .213), (.295, .189), (.372, .181)):
        ring(.037, -.019, h, r, .018, gold)
    disk(.037, -.019, .375, .16, .018, ink)
    disk(.037, -.019, .389, .109, .017, lens)
    disk(.037, -.019, .402, .069, .017, night)
    disk(.003, .03, .418, .025, .009, ivory)


def ledger():
    for z in (.024, .124):
        box(0, 0, z, .764, .621, .041, merlot, .041)
    box(.013, 0, .074, .711, .588, .074, ivory, .031)
    box(-.343, 0, .075, .101, .631, .156, velvet, .035)
    for y in (-.222, -.158, .158, .222):
        box(-.343, y, .152, .096, .016, .012, gold)
    trim(.039, 0, .15, .58, .523, .037, .009, gold)
    star(.039, .099, .151, .104, gold)
    with at(.039, -.06, .151):
        text3d("HOTEL", .121, gold)
    for y in (-.139, -.181):
        box(.039, y, .154, .309, .012, .01, gold)


def satchel():
    box(0, 0, .067, .838, .663, .145, hide, .082, .042)
    box(0, .115, .155, .846, .476, .125, saddle, .107, .044)
    trim(0, .11, .217, .764, .395, .089, .008, ivory)
    for x in (-.253, .253):
        box(x, -.136, .186, .11, .351, .085, hide, .048)
        trim(x, -.184, .239, .145, .111, .029, .02, gold)
        disk(x, -.276, .233, .018, .017, brass)
    cord([(-.173, .259, .22), (-.153, .286, .298), (.153, .286, .298),
          (.173, .259, .22)], .026, hide)


def hatbox():
    for x, color in ((-.94, merlot), (0, teal), (.94, velvet)):
        disk(x, 0, .131, .381, .275, ivory, 32)
        disk(x, 0, .275, .415, .089, color, 32)
        disk(x, 0, .325, .396, .036, ivory, 32)
        for h, r in ((.042, .379), (.256, .418), (.346, .362), (.346, .312)):
            ring(x, 0, h, r, .012, gold)
        if x:
            box(x, 0, .352, .756, .109, .016, color)
            for s in (-1, 1):
                with at(x+.117*s, 0, .383, rz=.28*s):
                    trim(0, 0, 0, .23, .144, .068, .03, color)
            disk(x, 0, .399, .057, .059, gold)


def watch():
    box(0, 0, .052, .754, .696, .116, merlot, .097, .031)
    trim(0, 0, .11, .723, .67, .078, .018, gold)
    ring(.312, 0, .17, .079, .015, gold)
    disk(-.042, 0, .169, .295, .127, gold, 40)
    disk(-.042, 0, .237, .25, .021, ivory, 40)
    ring(-.042, 0, .25, .251, .016, brass, 40)
    for i in range(12):
        with at(-.042, 0, .255, rz=i*pi/6):
            box(0, .196, 0, .019, .058, .011, ink)
    cord([(-.16, .084, .267), (-.042, 0, .267), (.069, .126, .267)], .014, ink)
    disk(-.042, 0, .273, .03, .023, red)


def travel_lamp():
    with at(-.351, 0, .18, ry=pi/2):
        turn(0, 0, [(0, .19), (.061, .205), (.113, .15), (.156, .121),
                    (.479, .119), (.526, .191), (.562, .179), (.612, .116),
                    (.679, .097), (.7, .034)], brass)
        turn(0, 0, [(.147, .124), (.21, .157), (.39, .147), (.48, .111)], light)
        for j in range(6):
            with at(rz=j*pi/3):
                disk(.163, 0, .325, .013, .413, gold, 8)
        for h in (.104, .503):
            ring(0, 0, h, .171, .021, gold)
    for x in (-.306, .188):
        box(x, 0, .015, .091, .43, .081, hide)


def luggage():
    # Attachments inherit the piece pivot. The entire hierarchy tilts together.
    extras = [[], [("FoldedSilkCoat", .858, coat)], [("BrassTelescopeCase", 0, telescope)],
              [("VintageCamera", -.878, camera), ("HotelLedger", .86, ledger)],
              [("LeatherSatchel", .439, satchel)], [("IvoryMillinery", 0, hatbox)],
              [("PocketWatchBox", .449, watch)], [("BrassTravelLamp", .442, travel_lamp)]]
    for i, spec in enumerate(DEFS):
        w = spec["len"]*CELL-.19
        angle = 0 if spec["horiz"] else -pi/2
        h = [.487, .381, .264, .244, .335, .184, .336, .32][i]
        color = [red, green, navy, veneer, teal, ivory, plum, ochre][i]
        x = (spec["x"]-2.5+(spec["len"]-1)*.5*int(spec["horiz"]))*CELL
        y = (2.5-spec["y"]-(spec["len"]-1)*.5*int(not spec["horiz"]))*CELL
        with at(rz=angle):
            box(0, 0, h/2, w, .86, h, color, .132, .042)
            trim(0, 0, .061, w, .86, .138, .019, brass)
            trim(0, 0, h*.69, w, .86, .138, .016, hide)
            trim(0, 0, h-.027, w-.026, .844, .129, .016, gold)
            for s in (-1, 1):
                for side in (-1, 1):
                    u = (w/2-.122)*s
                    box(u, .324*side, h-.047, .196, .189, .103, brass, .084, .025)
                    disk(u, .324*side, h+.009, .031, .018, gold, 10)
                for sy in (-1, 1):
                    box(s*w*.291, .43*sy, h*.55, .134, .038, h*.39, brass, .018)
                if i in (0, 1, 4, 6, 7):
                    u = (.585 if not i else -.76 if spec["len"] == 3 else -.432)
                    if not i or s == -1:
                        box(u*s if not i else u, 0, h+.006, .133, .87, .034, hide, .022)
                        for sy in (-1, 1):
                            box(u*s if not i else u, .426*sy, h/2, .134, .032, h, hide)
                        trim(u*s if not i else u, -.252, h+.035, .176, .139, .026, .019, gold)
            if i == 3:
                for j in range(-2, 3):
                    box(0, j*.14, h+.005, w-.27, .129, .012, grain if j%2 else veneer)
            if i == 0:
                cord([(-.229, .313, h), (-.184, .342, h+.103), (.184, .342, h+.103),
                      (.229, .313, h)], .027, gold)
                box(0, .342, h+.103, .342, .077, .068, merlot, .034, .02)
                box(0, 0, h+.018, .845, .502, .046, gold, .093)
                box(0, 0, h+.049, .788, .454, .027, ivory, .079)
                with at(z=h+.073):
                    text3d("101", .486, ink, .016)
            else:
                # Keep every number facing the player, even on north-south pieces.
                cx = -.438 if i in (4, 6, 7) else -.563 if i == 1 else 0.
                cy = -.103 if i == 2 else 0.
                top = h + (.35 if i == 5 else .323 if i == 2 else .041)
                if i == 2:
                    for u in (-.16, .16):
                        box(u, -.207, h+.153, .079, .106, .312, brass)
                with at(cx, cy, top, rz=-angle):
                    disk(0, 0, 0, .28, .076, gold, 32)
                    disk(0, 0, .043, .244, .025, ink, 32)
                    with at(z=.067):
                        text3d(spec["tag"], .48, ivory, .015)
        root = commit(spec["name"].replace(" ", ""), (x, y, DECK))
        for name, dx, build in extras[i]:
            with at(rz=angle):
                with at(dx, 0, h+(.012 if i == 3 else 0)):
                    build()
            commit(name, parent=root)
        bounds = [v.co for obj in [root, *root.children] for v in obj.data.vertices]
        for axis, limit in enumerate((w+.052, .912) if not angle else (.912, w+.052)):
            assert max(abs(p[axis]) for p in bounds) <= limit/2, (root.name, axis)
        assert min(p.z for p in bounds) >= -1e-6 and max(p.z for p in bounds) < .77, root.name


def render(path):
    bpy.ops.object.camera_add(location=(.46, -5.35, 9.74))
    scene.camera = cam = bpy.context.object
    cam.rotation_euler = (Vector((.46, -.26, .35))-cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.sensor_fit = 'VERTICAL'
    cam.data.angle = 50*pi/180
    scene.world = bpy.data.worlds.new("Night sky")
    scene.world.color = (.29, .33, .5)
    for xyz, power, color in [((-3, -4, 8), 1175, (1, .82, .65)), ((5, 3, 6), 845, (.63, .85, 1))]:
        bpy.ops.object.light_add(type='AREA', location=xyz)
        obj = bpy.context.object
        obj.rotation_euler = (-Vector(xyz)).to_track_quat('-Z', 'Y').to_euler()
        obj.data.energy, obj.data.color, obj.data.size = power, color, 5
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 6
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1440, 810
    scene.render.resolution_percentage = 100
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


cabin()
trunk()
exit_port()
luggage()
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True,
                          export_animations=False, export_texcoords=False, export_tangents=False)
if "--render" in sys.argv:
    render(sys.argv[sys.argv.index("--render")+1])
