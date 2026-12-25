"""Author game props in meters, using Godot's X-right, Y-up coordinates."""

import argparse
from math import cos, pi, radians, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Vector


sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import beam, bevel, box, cylinder, lathe, material, merge, mesh, tube_ring
from booth_furniture import booth_furniture
from crew_hands import crew_pickup, vacuum_grip
from hotel_reception import hotel_reception
from party_dressing import paper_cup, party_debris, potted_palm
from service_props import cleanup_station, disco_skate, equipped_lobby_vac, lobby_vac, stage_remote, tube
from stage_kit import dance_stage, mirror_ball, stage_speaker
from venue_fixtures import lobby_pendant, neon_fixture, room_gate


def stage_fan():
    graphite = material("Graphite powder coat", "353e43", 0.19, 0.56)
    rubber = material("Caster rubber", "22282b", 0.02, 0.77)
    steel = material("Satin brushed steel", "c4c8c7", 0.38, 0.37)
    teal = material("Teal enamel", "16888b", 0.25, 0.32)
    brass = material("Satin brass", "e8aa52", 0.31, 0.38)
    forward, axle = (0, 0, 1), (1, 0, 0)
    for z in (-0.44, 0.44):
        box("Trolley crossmember", (0, -1.075, z), (2.54, 0.13, 0.16), graphite, 0.028)
    for side in (-1, 1):
        x = side * 1.13
        box("Trolley side rail", (x, -1.075, 0), (0.19, 0.13, 0.93), graphite)
        for z in (-0.38, 0.38):
            beam("Triangular support", (x, -1.04, z), (side * 1.09, -0.30, 0), 0.15, 0.14, graphite)
            box("Caster swivel plate", (x, -1.15, z), (0.20, 0.044, 0.20), steel, 0.01)
            for offset in (-0.067, 0.067):
                beam("Caster fork", (x + offset, -1.15, z + 0.025), (x + offset, -1.25, z), 0.035, 0.060, steel)
            cylinder("Caster tire", (x, -1.24, z), axle, 0.11, 0.12, rubber)
            cylinder("Caster pin", (x + side * 0.078, -1.24, z), axle, 0.036, 0.025, steel)
        cylinder("Tilt pivot", (side * 1.113, -0.30, 0), axle, 0.115, 0.10, graphite)
        cylinder("Tilt bolt", (side * 1.171, -0.30, 0), axle, 0.064, 0.034, steel, 12)

    lathe("Graphite shroud", (0, 0, 0), forward,
          [(1.092, -0.278), (1.157, -0.276), (1.182, -0.247), (1.182, 0.245),
           (1.151, 0.279), (1.088, 0.279), (1.067, 0.250), (1.067, -0.245)], graphite, 64)
    lathe("Teal trim band", (0, 0, 0), forward,
          [(1.173, -0.105), (1.185, -0.105), (1.191, -0.092), (1.191, 0.045),
           (1.185, 0.058), (1.173, 0.058)], teal, 64)
    for depth in (-0.281, 0.283):
        tube_ring("Rolled steel lip", (0, 0, depth), forward, 1.132, 0.050, steel, 64, 10)
    for i in range(7):
        tube_ring("Concentric front grille", (0, 0, 0.311), forward, 0.252 + i * 0.137, 0.012, steel, 36, 5)
    for i in range(8):
        angle = i * tau / 8
        x, y = cos(angle), sin(angle)
        start = Vector((0.16 * x, 0.16 * y, 0.318))
        end = Vector((1.125 * x, 1.125 * y, 0.309))
        cylinder("Radial grille spoke", (start + end) / 2, end - start, 0.019, (end - start).length, steel, 8, rounded=False)
    for i in range(4):
        tube_ring("Rear safety grille", (0, 0, -0.286), forward, 0.275 + i * 0.219, 0.012, graphite, 28, 5)
    for i in range(6):
        angle = i * tau / 6
        beam("Rear grille support", (0, 0, -0.281), (1.13 * cos(angle), 1.13 * sin(angle), -0.281), 0.035, 0.028, graphite)
    cylinder("Fixed grille badge", (0, 0, 0.335), forward, 0.195, 0.079, steel, 36)
    tube_ring("Machined badge groove", (0, 0, 0.374), forward, 0.150, 0.005, graphite, 28)
    cylinder("Motor mounting flange", (0, 0, -0.283), forward, 0.281, 0.043, graphite, 24, rounded=False)
    for i in range(6):
        angle = i * tau / 6
        cylinder("Motor flange bolt", (0.258 * cos(angle), 0.258 * sin(angle), -0.305),
                 forward, 0.011, 0.012, steel, 6, rounded=False)
    cylinder("Rear motor casing", (0, 0, -0.331), forward, 0.25, 0.223, graphite, 28)
    tube_ring("Motor cooling collar", (0, 0, -0.399), forward, 0.244, 0.015, steel, 24, 5)
    cylinder("Rear motor end cap", (0, 0, -0.434), forward, 0.219, 0.029, graphite, 20, rounded=False)
    lathe("Fixed bearing nose", (0, 0, 0), forward,
          [(0.094, -0.2475), (0.117, -0.2475), (0.117, -0.119), (0.094, -0.119)], steel, 12)

    box("Rear switch bezel", (0.126, 0.055, -0.450), (0.112, 0.091, 0.033), graphite, 0.008)
    box("Rear rocker switch", (0.126, 0.055, -0.469), (0.061, 0.059, 0.021), rubber, 0.005,
        direction=(0, 1, -0.21))
    cylinder("Cable strain relief", (0.151, 0.003, -0.459), (0, 1, 0), 0.022, 0.051, rubber, 10, rounded=False)
    # Follow the back of the spoke and rolled rim, then leave slack at the tilt pivot.
    cable = [(0.151, -0.014, -0.463), (0.158, -0.036, -0.468), (0.185, -0.052, -0.470),
             (0.224, -0.049, -0.461), (0.268, -0.032, -0.427), (0.305, -0.018, -0.356),
             (0.350, -0.008, -0.321), (1.026, -0.008, -0.321), (1.073, -0.019, -0.333),
             (1.110, -0.045, -0.349), (1.144, -0.091, -0.351), (1.151, -0.155, -0.350),
             (1.143, -0.221, -0.347), (1.151, -0.267, -0.324), (1.182, -0.301, -0.286),
             (1.202, -0.325, -0.230), (1.200, -0.353, -0.161), (1.176, -0.397, -0.096),
             (1.162, -0.459, -0.093), (1.173, -0.636, -0.172), (1.184, -0.815, -0.264),
             (1.196, -0.995, -0.355), (1.193, -1.044, -0.382), (1.166, -1.075, -0.409)]
    tube("Retained power cable", cable, [0.014] * len(cable), (0, 1, 1), rubber, sides=6)
    for x in (0.49, 0.89):
        box("Spoke cable clip", (x, -0.008, -0.308), (0.034, 0.039, 0.052), graphite, 0)
    box("Rim cable clip", (1.143, -0.221, -0.330), (0.037, 0.035, 0.051), graphite, 0)
    for x, y, z in ((1.162, -0.459, -0.093), (1.184, -0.815, -0.264), (1.193, -1.044, -0.382)):
        box("Stand cable clip", (x - 0.020, y, z), (0.066, 0.037, 0.048), graphite, 0)
    merge("FanHousing", list(bpy.context.scene.objects))

    rotor = [cylinder("Rotor hub", (0, 0, 0), forward, 0.222, 0.22, brass, 24),
             cylinder("Rotor spindle", (0, 0, -0.106), forward, 0.083, 0.042, brass, 12, rounded=False)]
    # Form two cambered skins with a narrow closed edge. The leading edge sits aft
    # of the trailing edge so the existing positive Z rotation pitches air forward.
    # Span, chord center, half chord, pitch in degrees, camber, and half thickness.
    sections = [(0.152, 0.000, 0.102, 38, 0.012, 0.015),
                (0.260, -0.005, 0.161, 35, 0.020, 0.014),
                (0.435, -0.006, 0.251, 31, 0.029, 0.013),
                (0.625, 0.027, 0.319, 27, 0.035, 0.012),
                (0.800, 0.049, 0.311, 23, 0.033, 0.011),
                (0.919, 0.054, 0.241, 19, 0.024, 0.009),
                (0.984, 0.047, 0.152, 15, 0.015, 0.008),
                (1.014, 0.038, 0.071, 13, 0.006, 0.006),
                (1.021, 0.035, 0.020, 12, 0.002, 0.005)]
    chord = (-1, -0.78, -0.40, 0, 0.40, 0.78, 1)
    stride = len(chord)
    skin_size = len(sections) * stride
    skin_faces = []
    for row in range(len(sections) - 1):
        for col in range(stride - 1):
            a = row * stride + col
            skin_faces.append((a, a + stride, a + stride + 1, a + 1))
    faces = [tuple(reversed(face)) for face in skin_faces]
    faces.extend(tuple(v + skin_size for v in face) for face in skin_faces)
    perimeter = [row * stride for row in range(len(sections) - 1)]
    perimeter.extend(range(skin_size - stride, skin_size - 1))
    perimeter.extend((row + 1) * stride - 1 for row in reversed(range(1, len(sections))))
    perimeter.extend(reversed(range(1, stride)))
    for a, b in zip(perimeter, perimeter[1:] + perimeter[:1]):
        faces.append((a, b, b + skin_size, a + skin_size))

    for i in range(3):
        angle = i * tau / 3 + pi / 11
        c, s = cos(angle), sin(angle)
        vertices = []
        for side in (-1, 1):
            for x, center, half_chord, pitch, camber, thickness in sections:
                pitch = radians(pitch)
                for u in chord:
                    across = half_chord * u
                    arch = 1 - u * u
                    y = center + across * cos(pitch)
                    z = -across * sin(pitch) + camber * arch + side * (0.003 + thickness * arch)
                    vertices.append((x * c - y * s, x * s + y * c, z))
        blade = mesh("Twisted brass blade", vertices, faces, brass, smooth=True)
        for face in list(blade.data.polygons)[2 * len(skin_faces):]:
            face.use_smooth = False
        rotor.append(blade)
    merge("FanRotor", rotor)


def main():
    builders = {
        "stage-fan": stage_fan,
        "cleanup-station": cleanup_station,
        "lobby-vac": lobby_vac,
        "lobby-vac-equipped": equipped_lobby_vac,
        "disco-skate": disco_skate,
        "stage-remote": stage_remote,
        "crew-pickup": crew_pickup,
        "vacuum-grip": vacuum_grip,
        "hotel-reception": hotel_reception,
        "dance-stage": dance_stage,
        "stage-speaker": stage_speaker,
        "mirror-ball": mirror_ball,
        "booth-furniture": booth_furniture,
        "room-gate": room_gate,
        "lobby-pendant": lobby_pendant,
        "neon-fixture": neon_fixture,
        "potted-palm": potted_palm,
        "paper-cup": paper_cup,
        "party-debris": party_debris,
    }
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("props", nargs="*", choices=builders)
    parser.add_argument("--output-dir", type=Path, default=Path(__file__).resolve().parents[2] / "assets/props")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for name in args.props or builders:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        builders[name]()
        bpy.ops.export_scene.gltf(filepath=str(args.output_dir / f"{name}.glb"), export_format="GLB",
                                  export_texcoords=False, export_animations=False,
                                  export_cameras=False, export_lights=False)


if __name__ == "__main__":
    main()
