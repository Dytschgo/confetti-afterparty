"""Ocean Terminal pneumatic post. Dimensions in metres, Godot +Z faces the room.

blender -b --factory-startup --python-exit-code 1 --python scripts/blender/port_dispatch.py
"""
from math import cos, sin, tau
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import box, cylinder, lathe, material, merge, mesh, tube_ring

ROOT = Path(__file__).resolve().parents[2]
UP = (0, 1, 0)
FRONT = (0, 0, 1)
PORT = (0, 1.24, 0)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    navy = material("Blue black iron", "112c3b", .23, .44)
    hull = material("Packet boat enamel", "136785", .16, .26)
    copper = material("Honey bronze", "eba35e", .61, .29)
    orange = material("Signal paint", "f27142", .11, .32)
    ivory = material("Salt white porcelain", "ffedc8", .06, .32, .14)
    aqua = material("Sea glass", "69e7ed", .12, .25, .66)
    parts = []
    add = parts.append

    def stamp(points, z, finish):
        # Thin painted enamel inlays. Mirror reversed outlines to keep +Z normals.
        verts = [(x, y, z) for x, y in points]
        order = list(range(len(verts)))
        if sum(x*v-u*y for (x, y), (u, v) in zip(points, points[1:] + points[:1])) < 0:
            order.reverse()
        add(mesh("Inlay", verts, [order], finish))

    def fastener(x, y, z, size=.017):
        add(cylinder("Hex bolt", (x, y, z), FRONT, size, .014, copper, 6, False))
        add(box("Slot", (x, y, z+.0075), (size*1.1, .004, .002), navy, 0))

    # The rear of the cabinet sits well behind the raised porthole. This leaves
    # a genuine throat between the receiving lip and the pressure shutter.
    add(box("Back casting", (0, 1.15, -.143), (1.14, 2.21, .39), navy, .083))
    add(box("Glazed shell", (0, 1.15, -.062), (1.11, 2.13, .307), hull, .075))
    add(box("Dock shoe", (0, .076, -.008), (1.47, .152, .649), navy, .042))
    add(box("Kick rail", (0, .155, -.009), (1.41, .057, .597), copper, .018))
    add(box("Skirt", (0, .211, -.021), (1.21, .105, .516), hull, .027))
    for s in (-1, 1):
        # A return manifold on either side with luminous pressure indicators.
        x = s*.602
        add(cylinder("Return riser", (x, 1.089, -.077), UP, .095, 1.86, orange, 18, False))
        for y in (.275, .68, 1.74, 1.99):
            add(cylinder("Compression fitting", (x, y, -.077), UP, .12, .078, navy, 16, False))
            add(cylinder("Brass collar", (x, y+.026, -.077), UP, .124, .024, copper, 16, False))
        add(box("Pipe head", (s*.53, 2.07, -.073), (.376, .155, .227), copper, .057))
        add(box("Glass guard", (x, 1.222, .059), (.145, .916, .141), navy, .034))
        add(box("Inspection tube", (x, 1.222, .132), (.079, .808, .051), aqua, .024))
        for y in (.844, 1.126, 1.318, 1.60):
            add(box("Strap", (x, y, .139), (.137, .032, .052), copper, .008))
        for y in (.408, .482, .556):
            add(box("Louvre", (s*.387, y, .099), (.161, .048, .047), navy, .012))
        fastener(.604*s, .077, .318, .026)

    # Orange barrel with a thick rolled lip, dark inward taper, raised rivets,
    # and concentric guide lights visible even at a grazing angle.
    add(lathe("Barrel", PORT, FRONT, [(.294,.083),(.471,.083),(.495,.12),
              (.48,.177),(.427,.204),(.401,.279),(.306,.276)], orange, 48))
    add(lathe("Funnel", PORT, FRONT, [(.183,.091),(.309,.091),(.312,.302),
              (.295,.307),(.238,.159)], navy, 48))
    add(cylinder("Pressure shutter", (0,1.24,.093), FRONT, .232,.013, navy, 40, False))
    add(tube_ring("Throat light", (0,1.24,.106), FRONT, .183,.008, aqua, 36, 5))
    add(tube_ring("Guide", (0,1.24,.186), FRONT, .246,.012, hull, 40, 5))
    add(tube_ring("Guide light", (0,1.24,.239), FRONT, .272,.009, aqua, 40, 5))
    add(lathe("Mouth bead", PORT, FRONT, [(.297,.261),(.421,.254),(.427,.287),
              (.419,.312),(.396,.323),(.324,.323),(.298,.312)], copper, 48))
    add(tube_ring("Gasket", (0,1.24,.32), FRONT, .313,.012, navy, 48, 6))
    for i in range(12):
        a = tau*i/12
        x, y = .372*cos(a), 1.24+.372*sin(a)
        add(cylinder("Socket", (x,y,.326), FRONT, .019, .011, navy, 8, False))
        add(cylinder("Stud", (x,y,.332), FRONT, .012, .008, ivory, 6, False))

    # Postal badge. Two thick chevrons point from the envelope to the mouth.
    add(box("Escutcheon", (0,.517,.114), (.509,.51,.086), copper, .038))
    add(box("Postal blue", (0,.517,.158), (.47,.478,.036), navy, .016))
    stamp([(-.15,.319),(.15,.319),(.15,.481),(-.15,.481)], .177, ivory)
    stamp([(-.15,.456),(0,.368),(.15,.456),(.15,.48),(0,.397),(-.15,.48)], .178, hull)
    for y in (.516,.617):
        stamp([(-.155,y),(0,y+.071),(.155,y),(.155,y+.055),
               (0,y+.126),(-.155,y+.055)], .178, orange if y < .6 else aqua)
    for s in (-1,1):
        for y in (.33,.703):
            fastener(.191*s,y,.182,.013)

    # Runtime owns the destination lettering and the changeable signal lens.
    # Label plane z=.330 and signal socket z=.260 have 5+ mm of clearance.
    add(box("Lettering shelf", (0,1.92,.155), (1.36,.329,.275), navy,.056))
    add(box("Brass frame", (0,1.92,.289), (1.312,.297,.044), copper,.02))
    add(box("Letter board", (0,1.92,.307), (1.252,.246,.035), navy,.016))
    add(box("Wing backplate", (0,2.185,.035), (1.273,.288,.17), hull,.047))
    for s in (-1,1):
        fastener(s*.592,1.92,.326)
        for i in range(3):
            reach = .583-.093*i
            y = 2.122+.071*i
            stamp([(s*.125,y),(s*(reach-.041),y),(s*reach,y+.05),(s*.125,y+.05)],
                  .122, ivory if i == 1 else copper)
    add(cylinder("Crown", (0,2.245,.012), FRONT,.227,.37,navy,36,False))
    add(cylinder("Signal", (0,2.245,.196), FRONT,.204,.043,orange,36,False))
    add(tube_ring("Signal rim", (0,2.245,.217), FRONT,.188,.012,copper,36,5))
    add(cylinder("Lamp seat", (0,2.245,.229), FRONT,.106,.043,navy,24,False))
    add(tube_ring("Lens retainer", (0,2.245,.247), FRONT,.089,.012,copper,28,6))
    for i in range(8):
        a = tau*i/8
        stamp([(.116*cos(a-.15),2.245+.116*sin(a-.15)),
               (.17*cos(a),2.245+.17*sin(a)),
               (.116*cos(a+.15),2.245+.116*sin(a+.15))], .219, ivory)

    obj = merge("PortDispatch", parts)
    bpy.context.view_layer.update()
    assert not obj.data.validate()
    obj.data.calc_loop_triangles()
    assert all(t.area > 1e-10 for t in obj.data.loop_triangles)
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    lo = tuple(min(p[i] for p in pts) for i in range(3))
    hi = tuple(max(p[i] for p in pts) for i in range(3))
    assert max(abs(lo[0]),hi[0]) <= .74 and max(abs(lo[1]),hi[1]) <= .34
    assert abs(lo[2]) < 1e-6 and hi[2] <= 2.48
    print("PORT DISPATCH", len(obj.data.loop_triangles), len(obj.data.materials), lo, hi, flush=True)
    bpy.ops.export_scene.gltf(filepath=str(ROOT/"assets/props/port-dispatch.glb"),
                              export_format="GLB", export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)


if __name__ == "__main__":
    build()
