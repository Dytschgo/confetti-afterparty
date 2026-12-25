"""Build the two club ceiling-mount GLBs in meters with Blender 5.3.1.

Run Blender with --background --factory-startup --python-exit-code 1
--python scripts/blender/build_ceiling_mounts.py [-- --output-dir PATH].
Both assets use the underside of the ceiling as local Y = 0.
"""

import argparse
from math import cos, sin, tau
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from prop_mesh import cylinder, lathe, material, merge, mesh


UP = (0, 1, 0)
ORIGIN = (0, 0, 0)


def mirror_ball_mount(graphite, brass):
    # Preserve the existing 29 mm bore, spindle clearance, 117 mm plate
    # recess and fastening pattern. Outside that hub the coffer is blank.
    rose = lathe("Motor canopy", ORIGIN, UP, [
        (0.029, -0.042), (0.130, -0.042), (0.151, -0.035),
        (0.158, -0.024), (0.158, 0.004), (0.117, 0.004),
        (0.117, -0.025), (0.029, -0.025),
    ], graphite, 24)
    sleeve = lathe("Fixed suspension sleeve", ORIGIN, UP, [
        (0.029, -0.097), (0.038, -0.097), (0.038, -0.061),
        (0.050, -0.046), (0.050, -0.040), (0.029, -0.040),
    ], graphite, 12)
    bushing = lathe("Brass swivel bushing", ORIGIN, UP, [
        (0.029, -0.108), (0.040, -0.108), (0.044, -0.104),
        (0.044, -0.093), (0.029, -0.093),
    ], brass, 8)
    for face in bushing.data.polygons:
        face.use_smooth = False
    fasteners = [cylinder("Rose fixing", (x, -0.044, 0), UP, 0.012, 0.010, brass, 6,
                          rounded=False) for x in (-0.106, 0.106)]

    # The camera sees the upper fitting foreshortened over the 958 mm globe.
    # A fan of ribs and an open ring leave the ceiling visible between them.
    frame = lathe("Stepped canopy rim", ORIGIN, UP, [
        (0.587, -0.036), (0.657, -0.036), (0.682, -0.018),
        (0.682, 0.003), (0.587, 0.003),
    ], graphite, 40)
    trim = lathe("Spun brass edge", ORIGIN, UP, [
        (0.610, -0.044), (0.644, -0.044), (0.653, -0.033),
        (0.606, -0.033),
    ], brass, 40)
    collar = lathe("Motor ferrule", ORIGIN, UP, [
        (0.124, -0.049), (0.153, -0.049), (0.165, -0.029),
        (0.137, -0.029),
    ], brass, 24)
    ribs = []
    for i in range(8):
        angle = i * tau / 8
        # Closed trapezoidal ribs with a short, broad shoe against the rim.
        rings = [(0.147, 0.036, -0.039), (0.530, 0.017, -0.030), (0.595, 0.043, -0.035)]
        vertices = [(r*cos(angle) - t*sin(angle), y, r*sin(angle) + t*cos(angle))
                    for r, w, bottom in rings
                    for t, y in ((-w, bottom), (-w, -0.004), (w, -0.004), (w, bottom))]
        faces = [(3, 2, 1, 0), (8, 9, 10, 11)]
        for row in (0, 4):
            for j in range(4):
                a, b = row + j, row + (j+1) % 4
                faces.append((a, b, b+4, a+4))
        ribs.append(mesh("Flared canopy rib", vertices, faces, brass))
    # Fold a pair of low stays into the two lateral ribs. The bend projects
    # behind each rib, so a guest sees a supporting yoke over the globe.
    # Their inner tongues sit inside the fixed sleeve, outside its 29 mm bore.
    for side in (-1, 1):
        sections = ((0.033, -0.080, 0, 0.012),
                    (0.396, -0.085, -0.052, 0.016),
                    (0.493, -0.024, 0, 0.014))
        vertices = [(side*x, y + dy, z + dz) for x, y, z, r in sections
                    for dy, dz in ((-r, -r), (r, -r), (r, r), (-r, r))]
        faces = [(3, 2, 1, 0), (8, 9, 10, 11)]
        for row in (0, 4):
            for j in range(4):
                a, b = row+j, row+(j+1)%4
                faces.append((a, b, b+4, a+4))
        if side < 0:
            faces = [tuple(reversed(face)) for face in faces]
        ribs.append(mesh("Folded suspension stay", vertices, faces, brass))
    merge("MirrorBallCeilingMount", [rose, sleeve, bushing, *fasteners, frame, trim, collar, *ribs])


def neon_mount(graphite, brass):
    # Keep both original clip axes. With only 95 mm from centre to soffit,
    # turn the stems outboard and pair them so the far tubes read as mounted.
    parts = []
    for x in (-1.605, 1.605):
        for side in (-1, 1):
            z = side * 0.259
            shoe = lathe("Ceiling shoe", (x, 0, z), UP, [
                (0.021, -0.024), (0.073, -0.024), (0.088, -0.014),
                (0.088, 0.004), (0.021, 0.004),
            ], graphite, 10)
            # Seven-sided bracket section in YZ. The inner heel overlaps
            # the graphite housing by 16 mm, missing the gasket and lens.
            profile = [(-0.141, 0.104), (-0.144, 0.170), (-0.066, 0.286),
                       (-0.016, 0.286), (-0.016, 0.222), (-0.086, 0.153),
                       (-0.086, 0.104)]
            n = len(profile)
            vertices = [(x + dx, y, side * depth) for dx in (-0.051, 0.051)
                        for y, depth in profile]
            faces = [(i, i+n, (i+1) % n+n, (i+1) % n) for i in range(n)]
            faces += [tuple(range(n)), tuple(reversed(range(n, 2*n)))]
            if side < 0:
                faces = [tuple(reversed(face)) for face in faces]
            lug = mesh("Folded hanger", vertices, faces, brass)
            pin = cylinder("Clamp bolt", (x, -0.113, side * 0.16), (1, 0, 0),
                           0.023, 0.132, graphite, 8, rounded=False)
            parts.extend([shoe, lug, pin])
    merge("NeonCeilingMount", parts)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=Path(__file__).resolve().parents[2] / "assets/props")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.output_dir.mkdir(parents=True, exist_ok=True)

    for name, build in (("mirror-ball-ceiling-mount", mirror_ball_mount), ("neon-ceiling-mount", neon_mount)):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        graphite = material("Graphite mounting hardware", "48565f", 0.25, 0.51, 0.055)
        brass = material("Brushed brass fasteners", "e4b971", 0.37, 0.42, 0.16)
        build(graphite, brass)
        bpy.ops.export_scene.gltf(filepath=str(args.output_dir / f"{name}.glb"), export_format="GLB",
                                  export_texcoords=False, export_animations=False,
                                  export_cameras=False, export_lights=False)


if __name__ == "__main__":
    main()
