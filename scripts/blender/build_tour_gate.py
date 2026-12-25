"""Export a +Z-facing Art Deco surround for the original 3.32 m hotel gate.

blender -b --factory-startup --python-exit-code 1 --python scripts/blender/build_tour_gate.py
Append -- --foundry to export the left-leaf destination plaque instead.
"""
from math import cos, pi, sin
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import box, cylinder, lathe, material, merge, mesh

ROOT = Path(__file__).resolve().parents[2]


def fan_sector(title, a, b, inner, outer, front, back, finish, steps=1):
    # A half sun with individually stepped radial keys, above the sign.
    verts, faces = [], []
    for j in range(steps + 1):
        angle = a + (b - a) * j / steps
        for r, z in ((inner, front), (outer, front), (outer, back), (inner, back)):
            verts.append((r*cos(angle), 3.60 + 0.66*r*sin(angle), z))
    for j in range(steps):
        for side in range(4):
            i = 4*j + side
            k = 4*j + (side+1) % 4
            faces.append((i,k,k+4,i+4))
    faces.extend([(0,3,2,1),tuple(range(len(verts)-4,len(verts)))])
    item = mesh(title,verts,faces,finish)
    assert not item.data.validate(), title
    return item


def tablet(title, center, width, height, cut, back, front, finish):
    """A chamfered eight-sided plate with its long face toward the player."""
    x,y = center
    w,h = width/2,height/2
    assert 0 < cut < min(w,h) and back < front
    shape = [(-w+cut,-h),(w-cut,-h),(w,-h+cut),(w,h-cut),
             (w-cut,h),(-w+cut,h),(-w,h-cut),(-w,-h+cut)]
    corners = [(x+u,y+v,z) for z in (back,front) for u,v in shape]
    sides = [(i,(i+1)%8,(i+1)%8+8,i+8) for i in range(8)]
    return mesh(title,corners,sides+[tuple(reversed(range(8))),tuple(range(8,16))],finish)


def timepiece(solid, lamps, dark, gold, opal):
    # The hotel's clocks all stopped at 2:15. The outer bezel projects over
    # the blank lintel, with a different depth for each moving hand.
    y = 3.307
    axis = (0,0,1)
    solid.append(cylinder("Dial",(0,y,0.283),axis,0.301,0.068,dark,48,False))
    solid.append(lathe("Rolled bezel",(0,y,0),axis,
                       [(0.260,0.305),(0.311,0.305),(0.311,0.326),
                        (0.294,0.343),(0.270,0.343),(0.260,0.330)],gold,48))

    def needle(name, angle, start, end, width, depth, finish):
        # Clockwise from 12. Keep the accents flat for a crisp small silhouette.
        dx,dy = sin(angle),cos(angle)
        profile = [(start,-width/2),(start,width/2),(end,width/2),(end,-width/2)]
        vertices = [(dx*r+dy*t,y+dy*r-dx*t,z) for z in (depth-0.012,depth) for r,t in profile]
        faces = [(0,3,2,1),(4,5,6,7)] + [(i,(i+1)%4,(i+1)%4+4,i+4) for i in range(4)]
        (lamps if finish == opal else solid).append(mesh(name,vertices,faces,finish))

    for hour in range(12):
        major = hour % 3 == 0
        needle("Inset index",hour*pi/6,0.184 if major else 0.208,0.244,
               0.031 if major else 0.018,0.326,opal if major else gold)
    needle("Hour hand",2.25*pi/6,-0.035,0.152,0.037,0.344,gold)
    needle("Minute hand",pi/2,-0.048,0.178,0.023,0.360,opal)
    solid.append(cylinder("Arbor",(0,y,0.350),axis,0.032,0.064,gold,16,False))
    solid.append(cylinder("Cabochon",(0,y,0.383),axis,0.018,0.012,dark,12,False))
    for sign in (-1,1):
        for j in range(4):
            x0,x1 = 0.26,1.57-0.183*j
            x = sign*(x0+x1)/2
            v = y+0.143-0.096*j
            solid.append(tablet("Wing",(x,v),x1-x0,0.064,0.029,0.249,0.276,gold))
            solid.append(tablet("Wing channel",(x,v),x1-x0-0.076,0.023,0.01,0.273,0.283,dark))


def foundry_plaque(solid, lamps, dark, gold, opal):
    """A compact ticket-shaped enamel sign fixed to the left lacquered leaf."""
    x, y = -0.93, 1.12
    # The back clears the fanned inlay at z=.232; four standoffs reach
    # the lacquer on either side of the recessed panel. The right edge
    # is 17 mm clear of the pull backplate, left edge inside the jamb.
    for label, w, h, cut, back, front, finish in [
        ("Mounting tray",1.08,.88,.086,.247,.272,dark),
        ("Rolled ticket rim",1.058,.858,.078,.270,.294,gold),
        ("Black jade reveal",1.020,.820,.068,.291,.303,dark),
        ("Fine brass keyline",.998,.798,.062,.301,.310,gold),
        ("Letter bed",.980,.780,.058,.308,.318,dark),
    ]:
        solid.append(tablet(label,(x,y),w,h,cut,back,front,finish))
    axis = (0,0,1)
    for sign in (-1,1):
        for dy in (-.326,.326):
            sx, sy = x+sign*.425, y+dy
            solid.append(cylinder("Brass spacer",(sx,sy,.212),axis,.030,.080,gold,12,False))
            solid.append(cylinder("Socket",(sx,sy,.322),axis,.028,.012,gold,12,False))
            solid.append(cylinder("Recess",(sx,sy,.329),axis,.019,.006,dark,12,False))
            solid.append(cylinder("Hex nut",(sx,sy,.334),axis,.014,.010,gold,6,False))
        # Inlay the signal in the upper wing. Keep the full enamel width
        # beside the entry and quota labels free of illuminated ornament.
        wing = (x+sign*.215,1.467)
        solid.append(tablet("Wing channel",wing,.286,.035,.012,.316,.325,gold))
        lamps.append(tablet("Wing light",wing,.264,.018,.007,.324,.332,opal))
        solid.append(tablet("Wing step",(x+sign*.244,1.430),.216,.019,.006,.316,.325,gold))
        lamps.append(tablet("Wake",(x+sign*.208,.786),.298,.021,.008,.317,.330,opal))
    for y0 in (1.449,.786):
        solid.append(tablet("Diamond bezel",(x,y0),.099,.099,.048,.317,.329,gold))
        lamps.append(tablet("Diamond prism",(x,y0),.061,.061,.030,.328,.340,opal))


def build(foundry=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    dark = material("Black jade", "14282f", 0.25, 0.39)
    gold = material("Champagne brass", "e7b779", 0.55, 0.28)
    opal = material("Cut opal", "ffd595", 0.0, 0.36, 0.68)
    solid, lamps = [], []

    def slab(label, at, dims, mat, bevel=0):
        (lamps if mat == opal else solid).append(box(label, at, dims, mat, bevel))

    # TourGate places both lines of text at z = 0.360. The opaque face covers
    # the door's centre lamp (front 0.3125) only behind the lettering.
    if foundry:
        foundry_plaque(solid, lamps, dark, gold, opal)
    else:
        solid.append(tablet("Marquee backing",(0,2.10),2.844,0.742,0.135,0.207,0.317,dark))
        solid.append(tablet("Marquee bevel",(0,2.10),2.811,0.702,0.122,0.315,0.330,gold))
        solid.append(tablet("Enamel destination",(0,2.10),2.757,0.648,0.106,0.328,0.339,dark))
        for side in (-1,1):
            solid.append(tablet("Indicator seat",(side*0.94,1.945),0.65,0.052,0.023,0.337,0.344,gold))
            lamps.append(tablet("Route indicator",(side*0.94,1.945),0.598,0.024,0.011,0.343,0.348,opal))

    slab("Destination lintel",(0,3.307,0.143),(3.356,0.573,0.218),dark,0.024)
    for y in (3.071,3.542):
        slab("Sign keyline",(0,y,0.257),(3.335,0.025,0.023),gold)
    slab("Crown shelf",(0,3.596,0.155),(3.43,0.068,0.292),gold,0.012)
    timepiece(solid,lamps,dark,gold,opal)
    solid.append(fan_sector("Lunette",0,pi,0.001,1.39,0.190,0.050,dark,38))
    solid.append(fan_sector("Brass arch",0,pi,1.348,1.402,0.24,0.14,gold,38))
    lamps.append(fan_sector("Transom",0,pi,1.215,1.265,0.209,0.184,opal,38))
    for k in range(19):
        a = (k+0.5)*pi/19
        tip = [1.11,0.80,0.98,0.80][(k-9)%4]
        solid.append(fan_sector("Sun ray",a-0.031,a+0.031,0.37,tip,0.237,0.182,gold))
        lamps.append(fan_sector("Fanlight",a-0.016,a+0.016,0.43,tip-0.064,0.246,0.230,opal))
    solid.append(fan_sector("Sun bezel",0,pi,0.30,0.385,0.281,0.15,gold,20))
    lamps.append(fan_sector("Rising sun",0,pi,0.001,0.32,0.265,0.17,opal,20))

    # Keep the back outside the original wall sconces and the face inside
    # the sweep boundary. Finish the threshold just beyond the old sill.
    for sign in (-1,1):
        x = sign * 1.809
        slab("Fluted jamb",(x,1.80,0.163),(0.292,3.60,0.213),dark,0.017)
        slab("Foot",(x,0.152,0.194),(0.328,0.304,0.282),dark,0.018)
        for height, w, d in ((0.089,0.34,0.341),(0.297,0.335,0.336),
                             (3.024,0.322,0.330),(3.547,0.321,0.326)):
            slab("Collar",(x,height,0.208),(w,0.044,d-0.06),gold,0.007)
        for offset in (-1,1):
            slab("Pinstripe",(x+offset*0.101,1.653,0.273),(0.022,2.68,0.026),gold)
        for j in range(5):
            y = 0.592+j*0.534
            solid.append(tablet("Lantern case",(x,y),0.156,0.514,0.049,0.263,0.284,gold))
            solid.append(tablet("Lens gasket",(x,y),0.127,0.486,0.040,0.282,0.291,dark))
            lamps.append(tablet("Jamb lens",(x,y),0.096,0.456,0.033,0.288,0.306,opal))
        for k in range(3):
            slab("Capital blades",(x+0.076*(k-1),3.29,0.273),(0.042,0.426,0.037),gold)
    slab("Fluted tread",(0,0.018,0.373),(3.294,0.036,0.232),dark,0.008)
    for z in (0.285,0.465):
        slab("Tread brass",(0,0.038,z),(3.274,0.007,0.021),gold)
    for j in range(-4,5):
        slab("Guide prism",(0.36*j,0.038,0.375),(0.29,0.009,0.042),opal)

    merge("TourPortal",solid)
    merge("SignalGlass",lamps)
    asset = "foundry-portal.glb" if foundry else "tour-portal.glb"
    bpy.ops.export_scene.gltf(filepath=str(ROOT/"assets/props"/asset), export_format="GLB",
                              export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)


if __name__ == "__main__":
    build("--foundry" in sys.argv)
