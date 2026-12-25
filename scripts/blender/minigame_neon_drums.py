"""Stage Drums | Blender 5.3 --background --python minigame_neon_drums.py

Pass -- --render for a temporary proof. Units are stage-local, Y up, +Z front.
A head is local Y=0. The cymbal origin is the hole between the two felts.
Stick and pedal X rotations are zero at contact, positive on the return.
"""
from math import cos, sin, tau, pi
from pathlib import Path
import json
import struct
import sys
import tempfile

import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
SCRIPT = Path(__file__).resolve()
sys.path.insert(0, str(SCRIPT.parent))
from hero_winter_ocean_neon_w2 import Model, X, Y, Z, finish, point, star

OUTPUT = SCRIPT.parents[2] / "assets/props/minigames/neon_drums.glb"
ZERO = Vector((0, 0, 0))
INK = finish("Obsidian hardware", "171932", .45, .27)
STEEL = finish("Blue chrome", "C8DCFD", .76, .19)
GILT = finish("Vermeil", "FFBD51", .68, .24)
FELT = finish("Charcoal felt", "261D38", .04, .81)
SKIN = finish("Frosted film", "E5E1FE", .1, .42)
OAK = finish("Hickory", "FFC484", .06, .31)
BRASS = finish("B20 bronze", "F3A136", .7, .30)
SUN = finish("Turned brass", "FFD36A", .64, .23)
BRONZE = finish("Bronze patina", "BD641F", .63, .32)
BLUE = finish("Midnight pearl", "283365", .43, .23)
ROSE = finish("Cherry burst", "CB205B", .37, .21)
VIOLET = finish("Iris candy", "6936BD", .35, .26)
ICE, HONEY, PINK, MINT = [
    finish(name, color, .12, .24, 1.2) for name, color in
    (("Arc ice", "24EFFF"), ("Arc honey", "FFCB43"),
     ("Arc fuchsia", "FF2986"), ("Arc mint", "35FFAD"))
]
nodes = {}


def rot(axis, angle):
    return Matrix.Rotation(angle, 3, axis)


def place(name, geometry=None, at=ZERO, basis=None, parent=None):
    if geometry is None:
        obj = bpy.data.objects.new(name, None)
        bpy.context.collection.objects.link(obj)
    else:
        obj = geometry.build(name)
    if parent:
        obj.parent = parent
    obj.location = point(at)
    if basis is not None:
        convert = rot('X', pi / 2)
        obj.rotation_mode = 'QUATERNION'
        obj.rotation_quaternion = (convert @ basis @ convert.transposed()).to_quaternion()
    nodes[name] = obj
    return obj


def radial(a):
    return X * cos(a) + Z * sin(a)


def band(k, radius, h, width, mat, thick=.01, steps=48):
    k.turn(ZERO, [(radius-thick, h-width/2), (radius, h-width/2),
                  (radius, h+width/2), (radius-thick, h+width/2)],
           mat, count=steps, loop=True)


def notes(parent, name, radius, h, lamp, kick=False):
    """A continuous light pipe, segmented beat index and four diamond cues."""
    k = Model()
    k.ring(Y*h, radius, .027 if kick else .021, lamp, count=72)
    for i in range(24):
        a = i*tau/24
        normal, tangent = radial(a), radial(a+pi/2)
        p = normal*(radius-.073) + Y*h
        if i % 6 == 0:
            k.prism(p, [(.04, 0), (0, .045), (-.04, 0), (0, -.045)],
                    .012, lamp, tangent, normal)
        else:
            length = radius*.067
            k.rod(p-tangent*length, p+tangent*length, .009, lamp, count=6)
    place(name+"Notes", k, parent=parent)


def drum(name, at, pitch, r, depth, enamel, lamp, n, active=False):
    group = place(name+"Mount", at=at, basis=rot('X', pitch))
    kick = name == "Kick"
    k = Model()
    # Recessed skins, rolled hoops and a two-tone, pinstriped maple barrel.
    k.turn(ZERO, [(r-.04, -depth+.018), (r, -depth+.04),
                  (r, -.04), (r-.04, -.018)], enamel, count=48)
    k.disk(-Y*.019, r-.022, .038, INK if kick else SKIN, count=48)
    k.disk(-Y*(depth-.019), r-.022, .038, INK, count=48)
    band(k, r+.004, -depth*.5, depth*.32, BLUE)
    for sign in (-1, 1):
        band(k, r+.008, -depth*(.5+.175*sign), .013, GILT)
        h = 0 if sign == 1 else -depth
        k.turn(Y*h, [(r-.037, -.041), (r+.018, -.041), (r+.034, -.027),
                     (r+.034, .024), (r+.023, .038), (r-.032, .038),
                     (r-.043, .022), (r-.043, -.026)], STEEL, count=48, loop=True)
        band(k, r+.037, h, .025, INK)
        k.ring(Y*(h+.031*sign), r+.008, .012, GILT, count=48)
        band(k, r+.01, h-.073*sign, .026, lamp)
    # Twin-ended tension casings, separate rods and hex nuts at each flange.
    for i in range(n):
        a = (i+.5)*tau/n
        normal = radial(a)
        p = normal*(r+.054)
        k.rod(p-Y*depth, p, .016, STEEL, count=8)
        center = p-Y*depth*.5
        k.rod(center-normal*.075, center, .061, INK, count=8)
        k.turn(center, [(.031, -depth*.21), (.045, -depth*.18),
                        (.05, 0), (.045, depth*.18), (.031, depth*.21)], STEEL, count=8)
        k.rod(center+normal*.037, center+normal*.056, .026, GILT, count=6)
        for h in (-depth, 0):
            q = p+Y*h
            k.rod(q-normal*.047, q, .032, STEEL, count=8)
            k.rod(q-Y*.045, q+Y*.045, .029, GILT, count=6)
            k.rod(q+Y*.045, q+Y*.057, .019, INK, count=6)
    if kick:
        # Offset star crest leaves a flat patch at the beater.
        k.ring(Y*.007, .66, .009, GILT, count=64)
        k.ring(Y*.006, .625, .005, STEEL, count=64)
        star(k, -Z*.342+Y*.014, .226, GILT, X, -Z, .022)
        star(k, -Z*.342+Y*.033, .143, ICE, X, -Z, .018)
        for side in (-1, 1):
            for i, height in enumerate((.12, .21, .34, .18, .09)):
                p = X*side*(.255+i*.069)+Y*.013
                k.rod(p-Z*height*.5, p+Z*height*.5, .016, ICE if i%2 else STEEL)
        k.disk(Y*.003, .17, .006, FELT, count=32)
    else:
        k.ring(Y*.003, r*.49, .005, GILT)
        k.ring(Y*.003, r*.46, .004, BLUE)
        badge = Z*(r+.013)-Y*depth*.5
        k.disk(badge, .085, .035, GILT, Z, 16)
        k.disk(badge+Z*.022, .068, .016, INK, Z, 16)
        star(k, badge+Z*.036, .056, lamp, depth=.014)
    shell = place(name+"Shell", k, parent=group)
    if active:
        notes(shell, name, r-.092, .024 if kick else .019, lamp, kick)
    return group


def tripod(k, base, height, spread, angle):
    # Double-braced stand, height collars, knurled wing screw and rubber shoes.
    k.rod(base+Y*.14, base+Y*height, .033, STEEL, count=12)
    k.rod(base+Y*.15, base+Y*height*.63, .05, INK, count=12)
    for h in (.17, .5, height*.63):
        p = base+Y*h
        k.disk(p, .077, .084, STEEL, count=12)
        k.disk(p, .08, .023, GILT, count=12)
    knob = base+Y*height*.63
    k.rod(knob, knob+X*.142, .023, STEEL)
    k.rod(knob+X*.139-Y*.048, knob+X*.139+Y*.048, .023, INK)
    for j in range(3):
        d = radial(angle+tau*j/3)
        end = base + d*spread + Y*.061
        k.rod(base+Y*.515, end, .033, STEEL)
        k.rod(base+Y*.175, end.lerp(base+Y*.515, .34), .017, GILT)
        k.disk(end-Y*.018, .068, .086, FELT, count=10)
    k.disk(base+Y*height, .074, .074, STEEL, count=12)


def stick(parent, name, target, yaw, lamp):
    # Tip sphere tangent to the contact patch. The grip pivot is one unit back.
    tip = Vector((0, -.31, -1))
    axis = tip.normalized()
    k = Model()
    k.turn(ZERO, [(.026, -.22), (.043, -.207), (.043, -.12), (.04, .49),
                  (.032, .77), (.021, .96), (.027, 1.02)], OAK, axis, 14)
    k.rod(axis*-.165, axis*.165, .046, INK, count=14)
    for s in (-.174, -.106, .103, .172, .42):
        k.disk(axis*s, .047, .022, lamp, axis, 12)
    k.disk(axis*.815, .034, .056, GILT, axis, 12)
    k.oval(tip, (.05, .05, .05), SKIN, 16, 12, axes=(X, Z, Y))
    place(name+"Stick", k, target+Y*.05-rot('Y', yaw)@tip,
          rot('Y', yaw)@rot('X', .54), parent)


def bass():
    drum("Kick", (-.89, 1.21, .95), pi/2, 1.036, 1.47, VIOLET, ICE, 12, True)
    k = Model()
    for side in (-1, 1):
        for z in (-.28, .67):
            foot = Vector((-.89+side*1.12, .055, z+.074))
            joint = Vector((-.89+side*.916, .72, z))
            k.rod(joint, foot, .039, STEEL)
            k.rod(joint, joint.lerp(foot, .46), .059, INK)
            k.disk(foot, .087, .11, FELT, count=12)
            k.disk(foot+Y*.06, .068, .033, GILT, count=12)
    place("KickSpurs", k)
    pedal = place("KickPedal", at=(-.89, 0, 1.23))
    k = Model()
    k.box((0, .033, .31), (.448, .066, .94), INK, .046)
    k.box((0, .08, .674), (.34, .037, .186), STEEL, .018)
    axle = Y*.34
    for sign in (-1, 1):
        post = X*sign*.163
        k.rod(post+Y*.063, post+axle, .038, STEEL)
        k.disk(post+axle, .065, .065, GILT, X, 12)
        k.rod(axle+X*sign*.079, axle+X*sign*.207, .035, STEEL)
        k.box((sign*.169, .099, .59), (.052, .103, .086), INK, .013)
    k.rod((-.18, .128, .59), (.18, .128, .59), .018, GILT)
    k.rod(axle+X*.123, X*.123+Y*.10, .017, GILT)
    place("PedalFrame", k, parent=pedal)
    k = Model()
    k.disk(ZERO, .067, .16, INK, X, 16)
    tip = Vector((0, .87, -.164))
    k.rod(ZERO, tip, .024, STEEL)
    k.rod(ZERO, tip*.22, .04, GILT)
    k.oval(tip, (.11, .11, .11), SKIN, 20, 16)
    k.ring(tip, .108, .009, ICE, Z, 24)
    place("KickBeater", k, axle, rot('X', .43), pedal)
    k = Model()
    k.box((0, 0, -.285), (.215, .047, .586), STEEL, .024)
    for j in range(7):
        k.box((0, .027, -.1-j*.061), (.174, .013, .029), ICE if j == 5 else FELT, .004)
    place("Footboard", k, (0, .128, .59), rot('X', .22), pedal)
    # The drive strap follows the toe through the footboard's entire stroke.
    k = Model()
    k.box((0, -.09, 0), (.071, .18, .018), FELT, .006)
    for j in range(5):
        k.rod((-.04, -.03-j*.03, 0), (.04, -.03-j*.03, 0), .009, GILT, count=8)
    strap = place("PedalStrap", k, (0, .34, .062), parent=pedal)
    toe = Vector((0, .128, .59))+rot('X', .22)@Vector((0, .024, -.54))
    delta = toe-Vector((0, .34, .062))
    strap.rotation_quaternion = point(-Y).rotation_difference(point(delta))
    strap.rotation_mode = 'QUATERNION'
    strap.scale.z = delta.length/.18


def drums():
    bass()
    snare = Vector((.99, 1.86, 1.02))
    mount = drum("Snare", snare, .23, .63, .42, ROSE, HONEY, 10, True)
    stick(mount, "Snare", -Z*.025, -.61, HONEY)
    bottom = snare - rot('X', .23)@Y*.42
    k = Model()
    base = Vector((bottom.x, 0, bottom.z))
    tripod(k, base, bottom.y-.25, .514, .66)
    for j in range(3):
        p = bottom+rot('X', .23)@(radial(.45+tau*j/3)*.583-Y*.06)
        k.rod(bottom-Y*.25, p, .026, STEEL)
        k.disk(p, .046, .064, FELT, count=10)
    # Parallel snare wires under the resonant head.
    for j in range(-4, 5):
        p = bottom+rot('X', .23)@(Y*-.012+Z*j*.018)
        k.rod(p-X*.59, p+X*.59, .005, GILT, count=6)
    place("SnareTripod", k)
    floor = Vector((2.47, 2.18, -.03))
    tom = drum("FloorTom", floor, .105, .73, 1.09, VIOLET, PINK, 10, True)
    stick(tom, "Tom", Z*.088, .52, PINK)
    k = Model()
    for j in range(3):
        d = radial(.44+tau*j/3)
        join = floor+rot('X', .105)@(d*.768-Y*.83)
        foot = Vector((floor.x, .049, floor.z))+d*.9
        k.rod(join, foot, .035, STEEL)
        k.disk(join, .059, .13, INK, count=10)
        k.disk(join, .063, .038, GILT, count=10)
        k.disk(foot, .071, .098, FELT, count=10)
    place("FloorTomLegs", k)
    k = Model()
    # The rack crossbar sits behind the kick. Two ball clamps carry the toms.
    for i, (x, h, r) in enumerate(((-1.52, 3.096, .508), (-.24, 3.155, .55))):
        top = Vector((x, h, -.09))
        drum("RackTom"+str(i+1), top, .29, r, .586, ROSE, PINK, 8)
        joint = top-rot('X', .29)@Y*.586
        elbow = Vector((x, joint.y-.117, -.79))
        k.rod(joint-Y*.026, elbow, .044, STEEL)
        k.rod(elbow, Vector((x, 2.18, -.79)), .045, STEEL)
        k.disk(joint-Y*.024, .088, .068, INK, count=12)
        k.oval(elbow, (.071,)*3, GILT)
    k.rod((-.89, 1.94, -.79), (-.89, 2.22, -.79), .06, STEEL)
    k.rod((-.89, 1.94, -.79), (-.89, 1.94, -.49), .055, INK)
    k.rod((-1.61, 2.18, -.79), (-.15, 2.18, -.79), .051, STEEL)
    for x in (-1.52, -.89, -.24):
        k.disk((x, 2.18, -.79), .079, .1, INK, X, 12)
    place("RackClamps", k)


def cymbal(name, at, radius, tilt, base, angle):
    mount = place(name+"Mount", at=at, basis=tilt)
    k = Model()
    # Lathed inner bell, grooved shoulder, flat striking annulus and rolled edge.
    profile = [(.047, .011), (.105, .01), (.149, -.006), (.193, -.054),
               (.24, -.08), (.32, -.094), (.45, -.107), (.58, -.13),
               (.65, -.14), (.77, -.14), (.92, -.156), (1, -.173)]
    upper = [(r*radius, h) for r, h in profile]
    lower = [(r, h-.018) for r, h in upper]
    k.turn(ZERO, lower+upper[::-1], BRASS, count=80, loop=True)
    for j, ((r0, h0), (r1, h1)) in enumerate(zip(upper, upper[1:])):
        if j in (0, 8):
            continue
        for f in (.25, .75):
            r = r0+(r1-r0)*f
            h = h0+(h1-h0)*f
            k.ring(Y*h, r, .004, SUN if f < .5 else BRONZE, count=72)
    k.ring(-Y*.171, radius-.003, .009, SUN, count=80)
    plate = place(name+"Cymbal", k, parent=mount)
    if name == "Crash":
        notes(plate, name, radius*.964, -.143, MINT)
        stick(mount, "Crash", Z*(.71*radius)-Y*.14, .59, MINT)
    # Spindle and washers are fixed. The plate rocks in the clearance hole.
    k = Model()
    k.rod(-Y*.25, Y*.16, .024, STEEL)
    for s in (-1, 1):
        # A dished underside allows the bell to tilt without cutting the felt.
        lip = .016 if s > 0 else .013
        k.turn(ZERO, [(.026, lip), (.047, lip+.003), (.084, lip+.012),
                      (.085, .058), (.077, .063), (.026, .063)], FELT,
               axis=Y*s, count=20, loop=True)
        k.disk(Y*s*.071, .083, .019, STEEL, count=20)
    k.disk(Y*.105, .046, .055, INK, count=10)
    for s in (-1, 1):
        k.rod(Y*.112, X*s*.101+Y*.145, .024, STEEL)
    place(name+"Felts", k, parent=mount)
    k = Model()
    height = at.y-.791
    tripod(k, base, height, .481, angle)
    hinge = base+Y*height
    socket = at-tilt@Y*.239
    direction = (socket-hinge).normalized()
    k.rod(hinge-direction*.351, socket, .034, STEEL)
    k.rod(hinge-direction*.351, hinge-direction*.178, .063, INK)
    for p in (hinge, socket):
        k.disk(p, .087, .118, INK, X, 16)
        k.disk(p, .057, .142, GILT, X, 12)
    place(name+"Boom", k)


def proof():
    # Proof the serialized asset, including hierarchy and exported pivot rotations.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    bpy.ops.import_scene.gltf(filepath=str(OUTPUT))
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 7
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1360
    scene.render.resolution_y = 840
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Backstage")
    scene.world.color = (.065, .062, .14)
    floor = Model()
    floor.box((0, -.12, 0), (26, .24, 22), BLUE)
    floor.build("Stage")
    for p, energy, rgb, size in [((-3, 7, 4), 790, (.78, .87, 1), 5),
                                  ((4, 5, 2), 540, (1, .65, .47), 3),
                                  ((-2, 4, -3), 830, (1, .09, .39), 3),
                                  ((4, 3, -4), 610, (.1, .65, 1), 2)]:
        bpy.ops.object.light_add(type="AREA", location=point(p))
        lamp = bpy.context.object
        lamp.data.energy, lamp.data.color, lamp.data.size = energy, rgb, size
        lamp.rotation_euler = (point((0, 1.6, 0))-lamp.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.camera_add(location=point((0, 5.05, 9.55)))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (point((0, 1.9, .45))-cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 38
    scene.render.filepath = str(Path(tempfile.gettempdir()) / "neon-drums-proof.png")
    bpy.ops.render.render(write_still=True)
    print(scene.render.filepath)


def main():
    assert bpy.app.version[:2] == (5, 3)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    drums()
    cymbal("Crash", Vector((2.14, 3.77, -.91)), 1.026,
           rot('Z', -.112)@rot('X', .21), Vector((1.48, 0, -1.17)), .21)
    cymbal("Ride", Vector((-2.65, 3.58, -.76)), .987,
           rot('Z', .12)@rot('X', .23), Vector((-3.124, 0, -.383)), .4)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB",
                              export_texcoords=False, export_animations=False,
                              export_cameras=False, export_lights=False)
    data = OUTPUT.read_bytes()
    magic, version, size, length, kind = struct.unpack_from("<4sIIII", data)
    assert (magic, version, size, kind) == (b"glTF", 2, len(data), 0x4E4F534A)
    gltf = json.loads(data[20:20+length])
    assert {node["name"] for node in gltf["nodes"]} == nodes.keys()
    assert all(p.get("mode", 4) == 4
               for mesh in gltf["meshes"] for p in mesh["primitives"])
    triangles = sum(gltf["accessors"][p["indices"]]["count"]//3
                    for mesh in gltf["meshes"] for p in mesh["primitives"])
    print(f"Verified {size:,} bytes, {triangles:,} triangles, {len(nodes)} nodes: {', '.join(nodes)}")
    if "--render" in sys.argv:
        proof()


if __name__ == "__main__":
    main()
