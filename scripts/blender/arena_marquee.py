"""Build the Neon Arena fluted brass equalizer cabinet, centered and facing +Z.

Run with Blender in background mode. Install at (0, 5.72, -10.39).
Live display is 7.2 x 1.56 m on local z=.115. The backplate ends at .100.
"""
from math import cos, sin, pi, tau
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import box, cylinder, material, merge, mesh, tube_ring

ROOT = Path(__file__).resolve().parents[2]
FRONT = (0, 0, 1)


def plaque(name, outline, z, thickness, finish):
    """Extrude a planar loop with a known front winding."""
    n = len(outline)
    if sum(x*v - y*u for (x,y),(u,v) in zip(outline,outline[1:]+outline[:1])) < 0:
        outline = outline[::-1]
    points = [(x,y,depth) for depth in (z,z-thickness) for x,y in outline]
    faces = [tuple(range(n)),tuple(reversed(range(n,2*n)))]
    faces.extend((i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n))
    return mesh(name, points, faces, finish)


def chamfer(name, x, y, corner, z, depth, finish):
    loop = [(x-corner,y),(-x+corner,y),(-x,y-corner),(-x,-y+corner),
            (-x+corner,-y),(x-corner,-y),(x,-y+corner),(x,y-corner)]
    return plaque(name,loop,z,depth,finish)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    enamel = material("Midnight enamel","312747",.49,.32,.11)
    screen = material("Tinted glass","100F26",.1,.38,.08)
    gold = material("Polished champagne","F3BA70",.58,.29,.23)
    coral = material("Raspberry tube","FF398B",.04,.22,1.2)
    frost = material("Ice tube","62F2FF",.04,.22,1.12)
    pearl = material("Cabochon","FFF1CD",.03,.24,1.1)
    parts = []
    add = parts.append
    add(chamfer("Housing",4.36,1.013,.48,.048,.218,enamel))
    add(chamfer("Bright rim",4.28,.978,.42,.063,.04,gold))
    add(chamfer("Inset",4.19,.928,.39,.08,.028,enamel))
    add(chamfer("Inner rim",3.723,.855,.062,.089,.018,gold))
    add(chamfer("Display",3.684,.821,.04,.100,.017,screen))
    for side in (-1,1):
        # Steel struts land on the two pilasters where the rail has z=-10.77.
        x = side*13/7
        for h in (-.62,.62):
            add(box("Angle shoe",(x,h,-.354),(.215,.39,.052),enamel,.01))
            add(box("Anchor",(x,h,-.24),(.145,.19,.21),gold,.013))
        glow = coral if side < 0 else frost
        for i in range(3):
            # Stepped fold of each fan wing, with a fine colored optic inlay.
            y = .44-i*.318
            end = 5.233-i*.093
            def fin(name, inset, z, depth, mat):
                a, b = end-inset, 3.98
                yy = y-inset
                shape = [(side*b,yy), (side*a,yy),
                         (side*(a-.205+inset*1.5),y-.28+inset),(side*b,y-.28+inset)]
                add(plaque(name,shape,z,depth,mat))
            fin("Fin",0,-.009,.128,gold)
            fin("Lacquer",.023,.002,.037,enamel)
            fin("Lightpipe",.086,.017,.029,glow)
        # Recess the center like a vinyl record, then lift the eight-point star.
        x = side*4.215
        add(cylinder("Resonator",(x,0,.039),FRONT,.54,.127,enamel,40))
        for r,t,z,m in ((.498,.024,.105,gold),(.425,.029,.112,glow),
                        (.354,.010,.105,gold),(.31,.009,.105,gold)):
            add(tube_ring("Groove",(x,0,z),FRONT,r,t,m,40,6))
        for j in range(8):
            angle = j*tau/8
            a,b = cos(angle),sin(angle)
            length = .383 if j%2==0 else .249
            tip = (x+length*a,length*b,.123)
            p = (x+.09*a-.074*b,.09*b+.074*a,.106)
            q = (x+.09*a+.074*b,.09*b-.074*a,.106)
            add(mesh("Cut ray",[(x,0,.192),p,tip,q],[(0,2,1),(0,3,2),(1,2,3),(0,1,3)],gold))
        add(cylinder("Star lamp",(x,0,.175),FRONT,.094,.049,pearl,16))
        for s in (-1,1):
            for j in range(3):
                y = .944-j*.055
                half = 3.63-j*.18
                add(box("Hairline",(side*(half+1.01)*.5,s*y,.086),
                        (half-1.01,.031,.078),glow if j==0 else gold,.006))
            for j in range(12):
                add(cylinder("Chaser",(side*(.25+j*.31),s*1.013,-.04),FRONT,.036,.10,pearl,10,False))
            add(box("Lamp strip",(side*1.96,s*1.008,-.112),(3.68,.114,.107),enamel,.026))
        for i in range(4):
            add(box("Crest ridge",(side*(.125+i*.215),0.98,.038),
                    (.179,.26-.047*i,.11),gold,.018))
    ob = merge("ArenaMarquee",parts)
    bpy.context.view_layer.update()
    assert not ob.data.validate()
    ob.data.calc_loop_triangles()
    assert all(t.area>1e-10 for t in ob.data.loop_triangles)
    points = [ob.matrix_world @ v.co for v in ob.data.vertices]
    assert all(abs(v.x)<=5.25 and abs(v.z)<=1.12 and -.22<=v.y<=.381 for v in points)
    assert all(-v.y<.105 for v in points if abs(v.x)<3.6 and abs(v.z)<.78)
    print("MARQUEE",len(ob.data.loop_triangles),len(ob.data.materials))
    bpy.ops.export_scene.gltf(filepath=str(ROOT/"assets/props/arena-marquee.glb"),
                              export_format="GLB",export_texcoords=False,export_animations=False,
                              export_cameras=False,export_lights=False)


if __name__ == "__main__":
    build()
