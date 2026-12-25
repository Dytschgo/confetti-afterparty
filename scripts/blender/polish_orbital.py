"""Blender 5.3 remakes of the Orbital Pavilion's hand-coded props.

"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -noaudio \
    --python-exit-code 1 -P scripts/blender/polish_orbital.py [-- stem ...]

Game metres, Y up. Every mesh is one surface: the vertex colour is the dye and
its alpha picks the finish, exactly as in game/scale/maps/orbital/metalwork.gd,
so these parts match the rails and columns the game builds beside them.

  orbital_balustrade  gold and ice posts, gold and ice globe lamps
  orbital_lectern     the astronomer's lectern in the three site colours
  orbital_garden      fountain pedestal, tea pavilion, wisteria, drifting island
  orbital_crank       the linkage that carries the moon across the eclipse
"""

from math import atan2, cos, hypot, pi, sin, tau
from pathlib import Path
from random import Random
import json
import struct
import sys

import bmesh
import bpy
from mathutils import Vector, noise

SCRIPT = Path(__file__).resolve()
sys.dont_write_bytecode = True
sys.path.insert(0, str(SCRIPT.parent))
import hero_winter_ocean_neon_w2 as wo  # noqa: E402  (Model primitives)
from prop_mesh import point  # noqa: E402

OUTPUT = SCRIPT.parents[2] / "assets" / "props" / "rebuild"
X, Y, Z = wo.X, wo.Y, wo.Z
SIDES = (-1, 1)

# metalwork.gd: alpha 22 satin, 88 metal, c0 opal and crystal, ff lamp.
NIGHT, INK, BLUE = "111c3422", "1c2f5022", "36597722"
ENAMEL, DEEP, PEARL = "15717c22", "0f535f22", "d7e3e422"
COPPER, BRASS, EDGE, STEEL = "a2664288", "e7ad6388", "ffdf9b88", "89a7bf88"
AGED = "b97f4488"
ICE, HONEY, MILK, ORCHID = "6de7f4ff", "ffc779ff", "fff4daff", "ef9cffff"
OPAL_WARM, OPAL_ICE, OPAL_ROSE = "ffeccbc0", "8deefac0", "f3b4ffc0"


def rgba(code):
    return tuple(int(code[i:i + 2], 16) / 255 for i in (0, 2, 4, 6))


def blend(a, b, t):
    t = min(1.0, max(0.0, t))
    a, b = rgba(a) if isinstance(a, str) else a, rgba(b) if isinstance(b, str) else b
    return tuple(p + (q - p) * t for p, q in zip(a[:3], b[:3])) + (a[3],)


def n3(p, f=1.0, seed=0.0):
    return noise.noise(Vector((p[0] * f + seed, p[1] * f - seed * .7, p[2] * f + seed * 1.3)))


class Cast(wo.Model):
    """wo.Model whose materials are dye codes, or functions of the position."""

    def __init__(self):
        super().__init__()
        self.petals = []      # Open faces seen from both sides: (points, dye, normals)
        self.crease = .6      # Sharper folds than this keep their edge
        self.sheets = []      # Open faces with one visible side

    def rev(self, center, profile, dyes, count=24, axis=Y, loop=False, flute=None):
        """Revolve [(radius, height)], one dye per band. Radius 0 closes to a point."""
        center = Vector(center)
        u = axis.cross(Z).normalized() if abs(axis.dot(Z)) < .95 else X
        v = axis.cross(u)
        bands = len(profile) if loop else len(profile) - 1
        if isinstance(dyes, str) or callable(dyes):
            dyes = [dyes] * bands
        assert len(dyes) == bands, (len(dyes), bands)
        points, rows = [], []
        for row, (r, h) in enumerate(profile):
            if r == 0:
                rows.append([len(points)] * count)
                points.append(center + axis * h)
                continue
            rows.append(list(range(len(points), len(points) + count)))
            for i in range(count):
                a = i * tau / count
                q = r + (flute(a, row) if flute else 0)
                points.append(center + axis * h + q * (u * cos(a) + v * sin(a)))
        by_dye = {}
        for j in range(bands):
            lo, hi = rows[j], rows[(j + 1) % len(rows)]
            for i in range(count):
                k = (i + 1) % count
                face = [lo[i], lo[k], hi[k], hi[i]]
                face = tuple(dict.fromkeys(face))
                by_dye.setdefault(j, []).append(face)
        start = len(self.vertices)
        self.vertices.extend(tuple(p) for p in points)
        for j, faces in by_dye.items():
            dye = dyes[j]
            if dye not in self.materials:
                self.materials.append(dye)
            index = self.materials.index(dye)
            self.faces.extend(tuple(start + i for i in f) for f in faces)
            self.face_finishes.extend([index] * len(faces))
            self.smooth.extend([False] * len(faces))

    def globe(self, center, radius, dye, count=14, rows=8, squash=1.0):
        self.rev(center, [(0 if j in (0, rows) else radius * sin(pi * j / rows),
                           -radius * squash * cos(pi * j / rows)) for j in range(rows + 1)], dye, count)
        self.smooth[-count * rows:] = [True] * (count * rows)

    def hoop(self, center, radius, wire, dye, axis=Y, count=48, sides=6):
        self.rev(center, [(radius + wire * cos(i * tau / sides), wire * sin(i * tau / sides))
                          for i in range(sides)], dye, count, axis, True)
        self.smooth[-count * sides:] = [True] * (count * sides)

    def band(self, center, radius, width, height, dye, axis=Y, count=48, lip=.25):
        """A flat ring with chamfered edges."""
        w, h = width / 2, height / 2
        c = min(w, h) * lip * 2
        self.rev(center, [(radius + w, -h + c), (radius + w, h - c), (radius + w - c, h), (radius - w + c, h),
                          (radius - w, h - c), (radius - w, -h + c), (radius - w + c, -h), (radius + w - c, -h)],
                 dye, count, axis, True)

    def curve(self, path, radii, dye, count=6):
        """A round tube with parallel transported sections, so bends never twist."""
        path = [Vector(p) for p in path]
        if not isinstance(radii, (list, tuple)):
            radii = [radii] * len(path)
        u, rings = None, []
        for i, p in enumerate(path):
            t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            u = (u - t * u.dot(t)).normalized() if u else t.orthogonal().normalized()
            v = t.cross(u)
            rings.append([p + radii[i] * (u * cos(j * tau / count) + v * sin(j * tau / count)) for j in range(count)])
        self.loft(rings, dye, True)

    def petal(self, points, dye, normals):
        self.petals.append((points, dye, normals))

    def sheet(self, points, dye, normals):
        """One visible side of a cloth panel."""
        n = (points[1] - points[0]).cross(points[2] - points[0])
        if n.dot(sum(normals, Vector())) < 0:
            points, normals = points[::-1], normals[::-1]
        self.sheets.append((points, dye, normals))

    def gem(self, root, direction, length, width, dye, sides=6):
        """A cut crystal standing on root, with a sheared point."""
        self.rev(root, [(width * .72, -length * .16), (width, length * .12), (width * .86, length * .7),
                        (0, length)], dye, sides, Vector(direction).normalized())

    def build(self, name):
        for v in self.vertices:
            assert all(abs(c) < 100 for c in v)
        points = list(self.vertices)
        faces, dyes = list(self.faces), list(self.face_finishes)
        rounded = list(self.smooth)
        closed = len(faces)
        given = []
        open_faces = [(p, (1, -1)) for p in self.petals] + [(p, (1,)) for p in self.sheets]
        for (corners, dye, normals), sides in open_faces:
            if dye not in self.materials:
                self.materials.append(dye)
            for flip in sides:
                start = len(points)
                points.extend(tuple(p) for p in corners)
                order = range(len(corners)) if flip > 0 else reversed(range(len(corners)))
                order = list(order)
                faces.append(tuple(start + i for i in order))
                given.append([tuple(Vector(normals[i])) for i in order])
                dyes.append(self.materials.index(dye))
                rounded.append(True)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([point(p) for p in points], [], faces)
        if mesh.validate():
            raise ValueError(f"Invalid mesh topology: {name}")
        assert len(mesh.polygons) == len(faces)
        edit = bmesh.new()
        edit.from_mesh(mesh)
        edit.faces.ensure_lookup_table()
        bmesh.ops.recalc_face_normals(edit, faces=edit.faces[:closed])
        for face in edit.faces:
            face.smooth = True
        for edge in edit.edges:
            if len(edge.link_faces) == 2:
                soft = all(rounded[f.index] for f in edge.link_faces)
                edge.smooth = edge.calc_face_angle(0) < (1.25 if soft else self.crease)
        edit.to_mesh(mesh)
        edit.free()
        normals = [tuple(n.vector) for n in mesh.corner_normals]
        layer = mesh.color_attributes.new(name="Dye", type="FLOAT_COLOR", domain="CORNER")
        for polygon in mesh.polygons:
            dye = self.materials[dyes[polygon.index]]
            flat = None if callable(dye) else rgba(dye)
            for n, loop in enumerate(polygon.loop_indices):
                co = mesh.vertices[mesh.loops[loop].vertex_index].co
                layer.data[loop].color = flat or dye(Vector((co.x, co.z, -co.y)))
                if polygon.index >= closed:
                    normals[loop] = tuple(point(given[polygon.index - closed][n]))
        mesh.normals_split_custom_set(normals)
        mesh.materials.append(SCULPT)
        mesh.color_attributes.active_color = layer
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.select_set(True)
        return obj


SCULPT = bpy.data.materials.new("OrbitalSculpt")
SCULPT.use_backface_culling = True


def ship(stem, parts, limits):
    """Export, then check names, colours and bounds in the written file."""
    bpy.ops.object.select_all(action="DESELECT")
    for name, model in parts.items():
        obj = model.build(name)
        assert obj.name == name
    path = OUTPUT / (stem + ".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_texcoords=False, export_normals=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)
    data = path.read_bytes()
    gltf = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
    print(f"GLB {path.name} {len(data):,} bytes", flush=True)
    assert {n["name"] for n in gltf["nodes"]} == set(parts) == set(limits)
    for node in gltf["nodes"]:
        prims = gltf["meshes"][node["mesh"]]["primitives"]
        assert len(prims) == 1 and gltf["accessors"][prims[0]["attributes"]["COLOR_0"]]["type"] == "VEC4"
        box = gltf["accessors"][prims[0]["attributes"]["POSITION"]]
        lo, hi = limits[node["name"]]
        print("   {} {} tris  {} {}".format(node["name"], gltf["accessors"][prims[0]["indices"]]["count"] // 3,
              [round(v, 3) for v in box["min"]], [round(v, 3) for v in box["max"]]), flush=True)
        if any(box["min"][i] < lo[i] - .001 or box["max"][i] > hi[i] + .001 for i in range(3)):
            raise ValueError(f"{node['name']} leaves its place {lo} {hi}")
    for obj in list(bpy.context.selected_objects):
        bpy.data.objects.remove(obj, do_unlink=True)


def lathe_dir(a):
    return Vector((cos(a), 0, sin(a)))


# ------------------------------------------------------------ balustrade

def rail_post(trim, shine):
    """Foot on the plinth rail, a swelling enamel baluster, a drum the handrail runs through."""
    k = Cast()
    k.rev((0, 0, 0), [(.084, .14), (.084, .185), (.074, .197), (.057, .206), (.046, .228),
                      (.034, .245), (.047, .30), (.0485, .345), (.041, .365),
                      (.052, .374), (.052, .406), (.041, .415),
                      (.035, .47), (.030, .665), (.043, .685), (.043, .70),
                      (.066, .728), (.071, .745), (.071, .892), (.060, .908), (0, .914)],
          [trim, shine, BRASS, BRASS, EDGE, ENAMEL, ENAMEL, ENAMEL, BRASS, EDGE, BRASS,
           ENAMEL, ENAMEL, BRASS, EDGE, BRASS, EDGE, trim, shine, trim], 12)
    return k


def rail_lamp(opal, trim):
    """A calyx on the post drum, a smooth opal globe and a small finial."""
    k = Cast()
    k.rev((0, 0, 0), [(.050, .905), (.050, .922), (.029, .938), (.029, .962), (.046, .974), (.046, .984),
                      (.034, .994), (.082, 1.042), (.090, 1.058), (.080, 1.058)],
          [EDGE, BRASS, BRASS, BRASS, EDGE, BRASS, trim, EDGE, BRASS], 12)
    k.globe((0, 1.16, 0), .148, opal, 20, 12)
    k.rev((0, 0, 0), [(.040, 1.299), (.036, 1.312), (.013, 1.320), (.017, 1.334), (0, 1.352)],
          [BRASS, EDGE, BRASS, EDGE], 8)
    return k


# ------------------------------------------------------------ lecterns

def lectern(light, opal):
    """Origin on the floor under the column. The sign looks along +Z at z 0.4, y 1.56."""
    k = Cast()
    flute = lambda a, row: (.0085 * cos(16 * a) if 0 < row < 5 else 0)
    k.rev((0, 0, 0), [(.505, -.32), (.505, .06), (.490, .078), (.452, .084), (.452, .135), (.436, .152),
                      (.400, .160), (.385, .200), (.330, .222), (.255, .232), (.255, .262), (.236, .276)],
          [INK, EDGE, BRASS, ENAMEL, BRASS, EDGE, ENAMEL, BRASS, EDGE, BRASS, EDGE], 40)
    k.hoop((0, .110, 0), .455, .011, BRASS, count=40)
    k.rev((0, 0, 0), [(.222, .268), (.205, .32), (.168, .50), (.150, .70), (.158, .88), (.170, .905)],
          [DEEP, ENAMEL, ENAMEL, ENAMEL, ENAMEL], 64, flute=flute)
    for i in range(16):       # Fillets seated in the valleys of the flutes.
        d = lathe_dir((i + .5) * tau / 16)
        k.curve([d * r + Y * y for r, y in ((.199, .31), (.1615, .50), (.1435, .70), (.1515, .88))],
                .0052, BRASS, 5)
    k.rev((0, 0, 0), [(.176, .892), (.196, .902), (.196, .930), (.176, .942), (.205, .968), (.290, 1.010),
                      (.345, 1.050), (.352, 1.066), (.352, 1.088), (.338, 1.100), (.300, 1.104), (.110, 1.118),
                      (0, 1.118)],
          [EDGE, BRASS, EDGE, ENAMEL, ENAMEL, BRASS, EDGE, BRASS, EDGE, BRASS, INK, INK], 40)
    for i in range(20):
        d = lathe_dir((i + .5) * tau / 20)
        k.globe(d * .352 + Y * 1.077, .0095, MILK, 6, 4)
    # A turned mast carries the housing and the small armillary above it.
    k.rev((0, 0, 0), [(.092, 1.112), (.092, 1.135), (.058, 1.150), (.040, 1.20), (.036, 1.70), (.060, 1.712),
                      (.060, 1.735), (.030, 1.752), (.020, 1.775), (.020, 1.80), (0, 1.805)],
          [EDGE, BRASS, BRASS, ENAMEL, BRASS, EDGE, BRASS, BRASS, EDGE, BRASS], 16)
    # Housing: shell, stepped bezel, dark face. The face plane is z 0.397.
    def slab(w, h, r):
        return wo.rounded(w, h, r, 4)
    mid = Vector((0, 1.56, 0))
    def layers(rows, dyes):
        rings = [[mid + X * a + Y * b + Z * z for a, b in slab(w, h, r)] for w, h, r, z in rows]
        for j, dye in enumerate(dyes):
            k.loft([rings[j], rings[j + 1]], dye, False, caps=False)
        k.add(list(reversed(rings[0])), [tuple(range(len(rings[0])))], dyes[0])
    layers([(1.00, .36, .06, .175), (1.10, .45, .055, .20), (1.15, .49, .05, .235), (1.15, .49, .05, .30),
            (1.18, .51, .05, .312), (1.18, .51, .05, .395), (1.162, .492, .045, .412), (1.112, .442, .03, .412),
            (1.098, .428, .026, .397)],
           [ENAMEL, ENAMEL, ENAMEL, BRASS, BRASS, EDGE, BRASS, EDGE])
    face = [mid + X * a + Y * b + Z * .397 for a, b in slab(1.098, .428, .026)]
    k.add(face, [tuple(range(len(face)))], NIGHT)
    frame = slab(1.03, .36, .03)
    path = [mid + X * a + Y * b + Z * .3975 for a, b in frame]
    for p, q in zip(path, path[1:] + path[:1]):
        side = (q - p).normalized().cross(Z) * .0028
        k.petal([p - side, q - side, q + side, p + side], AGED, [Z] * 4)
    for s in SIDES:
        # Two lit keys under the name, and jewelled bosses on the bezel.
        key = mid + X * s * .43 - Y * .135
        k.prism(key + Z * .3985, wo.rounded(.13, .021, .010, 3), .006, light)
        k.rev(mid + X * s * .574 + Z * .404, [(.022, 0), (.020, .010), (.010, .015), (0, .016)],
              [EDGE, light, light], 12, Z)
        # Scrolled arms from the capital up to the shell.
        k.curve([Vector((s * x, y, z)) for x, y, z in ((.255, 1.09, .02), (.345, 1.115, .09), (.405, 1.17, .17),
                                                      (.415, 1.25, .225), (.40, 1.33, .235))],
                [.021, .020, .019, .018, .018], BRASS, 8)
        k.globe((s * .40, 1.335, .232), .030, EDGE, 10, 6)
        k.globe((s * .262, 1.108, .02), .032, EDGE, 10, 6)
    # Bracket from the mast into the back shell, and a sunburst for whoever walks round.
    k.globe(mid, .066, BRASS, 16, 10)
    k.rev(mid + Z * .03, [(.040, 0), (.036, .11), (.074, .135), (.080, .152)], [BRASS, BRASS, EDGE], 16, Z)
    back = mid + Z * .1745
    for i in range(22):
        a = i * tau / 22
        d = X * cos(a) + Y * sin(a)
        reach = .155 if i % 2 else .125
        if abs(d.x) > .1:
            reach = min(.40 if i % 2 else .30, reach / max(.35, abs(d.y)))
        side = d.cross(Z) * .009
        k.loft([[back + d * .085 + side, back + d * .085 - side, back + d * .085 - side - Z * .008,
                 back + d * .085 + side - Z * .008],
                [back + d * reach + side * .2, back + d * reach - side * .2,
                 back + d * reach - side * .2 - Z * .003, back + d * reach + side * .2 - Z * .003]], BRASS)
    # Armillary: opal heart, three gimbal rings and an axis pin.
    heart = Vector((0, 1.93, 0))
    k.globe(heart, .078, opal, 16, 10)
    tilt = Vector((.38, .92, .10)).normalized()
    k.rod(heart - Y * .135, heart + Y * .185, .0065, BRASS, count=6)
    k.globe(heart + Y * .197, .014, EDGE, 8, 5)
    k.band(heart, .180, .013, .030, BRASS, tilt, 40)
    k.hoop(heart, .160, .0065, EDGE, X, 32, 5)
    k.hoop(heart, .142, .0060, BRASS, Vector((.35, 0, .94)).normalized(), 32, 5)
    return k


# ------------------------------------------------------------ fountain pedestal

def pedestal():
    """Origin at the centre of the armillary, 1.41 m above the soil."""
    k = Cast()
    base = -1.41
    k.rev((0, 0, 0), [(.235, base), (.235, base + .05), (.215, base + .07), (.170, base + .09), (.150, base + .16),
                      (.105, base + .21), (.120, base + .235), (.120, base + .262), (.098, base + .28)],
          [BRASS, EDGE, BRASS, ENAMEL, BRASS, EDGE, BRASS, EDGE], 32)
    k.rev((0, 0, 0), [(.086, base + .27), (.083, base + .33), (.060, base + .92), (.060, base + .95)],
          BRASS, 60, flute=lambda a, row: .0080 * abs(cos(5 * a)) - .004)
    # Knop, then the bearing cup that holds the armillary's lower pin.
    k.rev((0, 0, 0), [(.074, -.485), (.090, -.475), (.090, -.455), (.072, -.445), (.105, -.415), (.112, -.385),
                      (.105, -.355), (.072, -.325), (.080, -.315), (.080, -.300), (.052, -.288), (.048, -.262),
                      (.092, -.222), (.118, -.195), (.122, -.180), (.112, -.172), (.092, -.176), (.050, -.196),
                      (0, -.196)],
          [EDGE, BRASS, EDGE, ENAMEL, ENAMEL, ENAMEL, ENAMEL, EDGE, BRASS, EDGE, BRASS, PEARL, PEARL, BRASS,
           EDGE, BRASS, COPPER, COPPER], 32)
    for i in range(12):
        d = lathe_dir(i * tau / 12)
        k.globe(d * .110 - Y * .385, .011, EDGE, 6, 4)
    k.rev((0, 0, 0), [(.050, -.20), (.044, -.165), (.026, -.150), (.021, -.085)], [EDGE, BRASS, EDGE], 14)
    return k


# ------------------------------------------------------------ tea pavilion

RADIUS, EAVE, OCULUS, CROWN = 4.01, 5.32, 1.845, 6.94


def roof_at(a, t, lift=0.0):
    """t 0 at the eaves, 1 at the skylight. The cloth hangs between its 16 ribs."""
    r = RADIUS + (OCULUS - RADIUS) * t
    y = EAVE + (CROWN - EAVE) * (t ** 1.18)
    span = (a / (tau / 16)) % 1.0
    y -= .085 * sin(pi * span) * sin(pi * min(1, t * .9 + .1))
    return Vector((cos(a) * r, y + lift, sin(a) * r))


def pavilion():
    k = Cast()
    gores, rows, steps = 32, 7, 3
    outside = ["cfe0e822", "ffd9b222"]
    inside = ["e99a7a22", "f0b08a22"]
    for i in range(gores):
        a0 = i * tau / gores
        for face, lift in ((1, .022), (-1, 0.0)):
            grid = [[roof_at(a0 + tau / gores * s / steps, j / rows, lift) for s in range(steps + 1)]
                    for j in range(rows + 1)]
            base = (outside if face > 0 else inside)[i % 2]

            def cloth(p, base=base, face=face):
                r = hypot(p.x, p.z)
                t = (RADIUS - r) / (RADIUS - OCULUS)
                fold = (atan2(p.z, p.x) / (tau / 16)) % 1.0
                shade = .13 * (1 - sin(pi * fold)) + (.10 * t if face > 0 else .16 * (1 - t))
                return blend(base, "3a2f6822" if face > 0 else "8c3f5a22", shade)
            verts = [p for row in grid for p in row]
            w = steps + 1
            faces = [(j * w + s, j * w + s + 1, (j + 1) * w + s + 1, (j + 1) * w + s)
                     for j in range(rows) for s in range(steps)]
            for f in faces:
                pts = [verts[q] for q in f]
                normals = []
                for q in f:
                    j, s = divmod(q, w)
                    a, t = a0 + tau / gores * s / steps, j / rows
                    du = roof_at(a + .01, t) - roof_at(a - .01, t)
                    dv = roof_at(a, min(1, t + .02)) - roof_at(a, max(0, t - .02))
                    n = dv.cross(du).normalized()
                    normals.append((n if n.y > 0 else -n) * face)
                k.sheet(pts, cloth, normals)
    for i in range(16):       # Ribs sit in the folds, half above and half below the cloth.
        a = i * tau / 16
        k.curve([roof_at(a, j / 6, .010) for j in range(7)], [.034, .032, .030, .028, .026, .024, .024], BRASS, 6)
    # Eaves: cyma moulding with an enamel frieze. Skylight: a lighter ring.
    k.rev((0, EAVE, 0), [(RADIUS + .085, -.080), (RADIUS + .098, -.066), (RADIUS + .078, -.050),
                         (RADIUS + .078, .012), (RADIUS + .100, .030), (RADIUS + .118, .062), (RADIUS + .108, .085),
                         (RADIUS - .070, .085), (RADIUS - .085, .070), (RADIUS - .085, -.050), (RADIUS - .060, -.080)],
          [EDGE, BRASS, ENAMEL, BRASS, EDGE, BRASS, BRASS, EDGE, BRASS, EDGE, BRASS], 96, loop=True)
    k.rev((0, CROWN, 0), [(OCULUS + .055, -.060), (OCULUS + .075, .0), (OCULUS + .055, .060), (OCULUS + .010, .085),
                          (OCULUS - .050, .060), (OCULUS - .062, .0), (OCULUS - .050, -.060), (OCULUS, -.078)],
          [BRASS, EDGE, BRASS, BRASS, EDGE, BRASS, EDGE, BRASS], 64, loop=True)
    # Thirty-two cloth scallops, each piped in brass, with a drop where two meet.
    # They stay as shallow as the old ones: the Twins goal ring shows right below.
    for i in range(gores):
        a0 = i * tau / gores
        top, low = EAVE - .064, .082
        outline = []
        for s in range(9):
            u = s / 8
            a = a0 + tau / gores * u
            drop = low * (1 - (2 * u - 1) ** 2) + .020
            outline.append((a, drop))
        hang = lambda a, y, bulge: lathe_dir(a) * (RADIUS + .012 + bulge) + Y * y

        def drape(p, base=outside[i % 2]):
            return blend(base, "3a2f6822", .28 * (EAVE - .06 - p.y) / .25)
        def lining(p, base=inside[i % 2]):
            return blend(base, "8c3f5a22", .1)
        for (a, d), (b, e) in zip(outline, outline[1:]):
            for lo, hi, g0, g1 in ((0, .5, 0, .020), (.5, 1, .020, .006)):
                pts = [hang(a, top - d * lo, g0), hang(b, top - e * lo, g0),
                       hang(b, top - e * hi, g1), hang(a, top - d * hi, g1)]
                out = [lathe_dir(a), lathe_dir(b), lathe_dir(b), lathe_dir(a)]
                k.sheet(pts, drape, out)
                k.sheet(pts, lining, [-n for n in out])
        k.curve([hang(a, top - d, .006) for a, d in outline], .0125, BRASS, 4)
        k.rev(hang(a0, top - .020, .006), [(0, -.062), (.016, -.040), (.012, -.022), (.010, .01)],
              [EDGE, BRASS, EDGE], 6)
    # Seven slim fluted columns. The open bay points along the bridge.
    for i in range(8):
        if i == 3:
            continue
        a = (i + .5) * tau / 8
        d, side = lathe_dir(a), Vector((-sin(a), 0, cos(a)))
        foot = d * RADIUS
        k.rev(foot, [(.150, -.10), (.150, .10), (.140, .115), (.122, .12), (.122, .30), (.134, .315), (.134, .345),
                     (.118, .36), (.104, .40)],
              [INK, BRASS, EDGE, PEARL, BRASS, EDGE, BRASS, EDGE], 20)
        top = EAVE - .080
        k.rev(foot, [(.095, .38), (.092, 1.4), (.080, top - .50)], PEARL, 40,
              flute=lambda b, row: .0055 * cos(10 * b))
        k.rev(foot, [(.086, top - .53), (.100, top - .52), (.100, top - .485), (.082, top - .47), (.080, top - .39),
                     (.096, top - .385), (.096, top - .362), (.080, top - .352), (.090, top - .27), (.122, top - .13), (.150, top - .055), (.156, top - .04), (.156, top),
                     (.130, top + .01)],
              [BRASS, EDGE, BRASS, ENAMEL, BRASS, EDGE, BRASS, PEARL, PEARL, BRASS, EDGE, BRASS, EDGE], 20)
        for leaf in range(8):
            b = leaf * tau / 8 + .2
            q = lathe_dir(b)
            k.curve([foot + q * r + Y * (top + y) for r, y in ((.074, -.365), (.095, -.27), (.128, -.16), (.158, -.10),
                                                              (.163, -.125))],
                    [.010, .013, .013, .010, .006], BRASS, 4)
        for s in SIDES:       # Quarter-round brackets follow the ring, not its chord.
            def at(sweep, y, a=a, s=s):
                return lathe_dir(a + s * sweep) * RADIUS + Y * y
            arch = [at(.018 + .146 * (1 - cos(pi / 2 * u / 8)), top - .74 + .74 * sin(pi / 2 * u / 8)) for u in range(9)]
            k.curve(arch, .0165, BRASS, 6)
            k.globe(arch[0], .027, EDGE, 8, 5)
            curl = [at(.060 + .030 * cos(v) * (1 - v / 9), top - .155 + .120 * sin(v) * (1 - v / 9))
                    for v in [n * .62 for n in range(11)]]
            k.curve(curl, .0085, EDGE, 5)
    return k


# ------------------------------------------------------------ wisteria

BARK, BARK_PALE, BARK_DARK = "7a465622", "a8707022", "3d223622"


def bark(p):
    ridge = .5 + .5 * sin(9 * atan2(p.z, p.x) + 7 * n3(p, 1.6))
    return blend(BARK_DARK, BARK_PALE, .16 + .55 * ridge + .5 * n3(p, 3.0))


def smooth_path(points, steps):
    """Catmull-Rom through the points."""
    points = [Vector(p) for p in points]
    ends = [2 * points[0] - points[1]] + points + [2 * points[-1] - points[-2]]
    path = []
    for i in range(1, len(ends) - 2):
        a, b, c, d = ends[i - 1:i + 3]
        for s in range(steps):
            t = s / steps
            path.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                              + (3 * b - a - 3 * c + d) * t ** 3))
    return path + [points[-1]]


def limb(k, points, r0, r1, dye, steps=4, sides=9, gnarl=.0, seed=0.0, flare=0.0):
    path = smooth_path(points, steps)
    u, rings = None, []
    for i, p in enumerate(path):
        t = i / (len(path) - 1)
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        u = (u - along * u.dot(along)).normalized() if u else along.cross(Z).normalized()
        v = along.cross(u)
        r = r0 + (r1 - r0) * t ** .8 + flare * max(0, 1 - t * 7) ** 2
        ring = []
        for j in range(sides):
            a = j * tau / sides
            d = u * cos(a) + v * sin(a)
            swell = 1 + gnarl * (.55 * sin(3 * a + 5 * t + seed) + .9 * n3(p + d * .2, 2.3, seed))
            ring.append(p + d * r * swell)
        rings.append(ring)
    k.loft(rings, dye, True)
    return path


def raceme(k, top, length, rng, mix):
    """A hanging cluster: open florets above, tight violet buds at the tip."""
    count = max(12, int(length * 23))
    sway = Vector((rng.uniform(-.07, .07), 0, rng.uniform(-.07, .07)))
    spine = lambda t: top + sway * t * t - Y * length * t
    k.curve([spine(t) for t in (0, .35, .7, 1)], [.007, .006, .005, .003], "5f7a4422", 3)
    colours = [("ff9ad4c0", "ffd9efc0"), ("c79bffc0", "ecdcffc0")][mix]
    for i in range(count):
        t = .05 + .95 * (i + .5) / count
        a = 2.39996 * i + rng.uniform(-.3, .3)
        d = lathe_dir(a)
        body = (.030 + .115 * min(1, t * 5) * (1 - t) ** .62)
        at = spine(t) + d * body
        size = (.090 * (1 - t) ** .5 + .030) * rng.uniform(.88, 1.12)
        side = Vector((-d.z, 0, d.x))
        n = (d + Y * .25).normalized()
        up = (Y * .80 + d * .45).normalized()
        banner = blend(colours[0], colours[1], .75 * (1 - t) * rng.uniform(.4, 1))
        keel = blend(colours[0], "7a3fd0c0" if mix else "c03fa8c0", .25 + .6 * t)
        # Folded banner and a darker keel under it, both rounded by their normals.
        root = at - d * .014
        edge = [(.44, .10), (.60, .52), (.30, .92)]
        k.petal([root] + [root + side * size * x + up * size * y for x, y in edge]
                + [root - side * size * x + up * size * y for x, y in reversed(edge)],
                paint(banner), [n] + [(n + side * x).normalized() for x, y in edge]
                + [(n - side * x).normalized() for x, y in reversed(edge)])
        tip = root + d * size * .62 - Y * size * .60
        k.petal([root + up * size * .16, root + side * size * .40 - Y * size * .16, tip, root - side * size * .40 - Y * size * .16],
                paint(keel), [n, (n + side * .8).normalized(), (n - Y * .5).normalized(), (n - side * .8).normalized()])


def paint(value):
    key = tuple(round(c * 24) / 24 for c in value[:3]) + (value[3],)
    return "".join(f"{round(c * 255):02x}" for c in key)


def spray(k, at, out, rng, size):
    """A pinnate leaf: paired leaflets along a drooping stalk."""
    side = out.cross(Y).normalized()
    for j in range(4):
        t = (j + 1) / 4
        p = at + out * size * t - Y * size * .55 * t * t
        for s in SIDES:
            d = (side * s + out * .55 - Y * .25).normalized()
            n = (Y + out * .3 + side * s * .25).normalized()
            w = d.cross(n).normalized() * size * .085
            length = size * (.50 - .07 * j)
            k.petal([p, p + d * length * .42 + w, p + d * length, p + d * length * .42 - w],
                    ["3f8f5522", "2f764a22", "5fa95a22"][(j + (s > 0) + rng.randint(0, 1)) % 3], [n] * 4)


def wisteria():
    """Origin at the foot outside the rail. +Z leads away from the tea deck."""
    k = Cast()
    rng = Random(417)
    # Glazed pot under the ledge with a mound of soil.
    k.rev((0, 0, 0), [(0, -.80), (.12, -.79), (.17, -.74), (.15, -.70), (.29, -.50), (.36, -.27), (.355, -.12),
                      (.33, -.05), (.375, -.035), (.385, .0), (.375, .035), (.335, .04), (.32, .02), (.16, .075), (0, .09)],
          [BRASS, BRASS, EDGE, ENAMEL, ENAMEL, ENAMEL, ENAMEL, BRASS, BRASS, EDGE, BRASS, BRASS, "4b344022",
           "4b344022"], 28)
    trunk = [(0, .0, 0), (.10, .55, .05), (.27, 1.15, .13), (.31, 1.75, .25), (.15, 2.4, .33), (-.07, 3.0, .33),
             (-.14, 3.55, .29), (-.06, 4.0, .30)]
    main = limb(k, trunk, .165, .105, bark, 5, 12, .20, 1.0, .10)
    # A second stem winds round the first and joins it at the crown.
    twin = []
    for i in range(0, len(main), 2):
        t = i / (len(main) - 1)
        a = 2.2 + t * tau * 1.45
        r = .165 - .055 * t + .035
        twin.append(main[i] + lathe_dir(a) * r * (1 if t < .93 else .5))
    limb(k, twin, .070, .045, bark, 2, 7, .16, 4.0, .05)
    for i in range(5):
        a = i * tau / 5 + .4
        d = lathe_dir(a)
        limb(k, [d * .10 + Y * .26, d * .19 + Y * .13, d * .29 + Y * .055, d * .33 + Y * .0], .058, .022, bark, 2, 6, .15, i)
    fork = main[-1]
    # Boughs: heading, reach and rise. Those over the deck stay under the eaves.
    boughs = [(.15, 1.75, 1.05), (.95, 1.65, 1.35), (1.75, 1.55, 1.5), (2.55, 1.6, 1.25), (3.35, 1.75, .95),
              (4.25, 1.55, .42), (5.10, 1.60, .40), (5.85, 1.60, .62)]
    hangs = []
    for n, (heading, reach, rise) in enumerate(boughs):
        d = lathe_dir(heading)
        side = Vector((-d.z, 0, d.x))
        bend = (-1) ** n * .16
        path = limb(k, [fork - Y * (.30 + .06 * (n % 3)), fork + d * reach * .28 + Y * rise * .42 + side * bend,
                        fork + d * reach * .64 + Y * rise * .86 - side * bend * .5,
                        fork + d * reach + Y * rise], .080, .024, bark, 4, 7, .16, n * 2.0)
        for j, i in enumerate((5, 7, 9, 11)):
            root = path[i]
            for s in SIDES:
                out = (d * .55 + side * s).normalized()
                tip = root + out * (.42 - .05 * j) + Y * (.05 - .03 * j)
                twig = [root, root.lerp(tip, .55) + Y * .07, tip]
                k.curve(twig, [.016, .012, .006], BARK, 4)
                hangs.append((tip, j, n))
                if (j + n + (s > 0)) % 4 == 0:
                    hangs.append((twig[1], j, n + 1))
                spray(k, tip + Y * .02, (out + Y * .15).normalized(), rng, rng.uniform(.30, .40))
        hangs.append((path[-1], 0, n))
        spray(k, path[-1], d, rng, .42)
        spray(k, path[8] + Y * .02, (side + Y * .3).normalized(), rng, .36)
    for tip, j, n in hangs:
        over = tip.z < .25
        length = rng.uniform(.50, .72) if over else rng.uniform(.62, 1.02)
        raceme(k, tip, length, rng, 1 if (n + j) % 3 == 0 else 0)
    return k


# ------------------------------------------------------------ drifting island

ROCK = ["5a467c22", "44356422", "9079b622"]
GEMS = ["c893ffc0", "ff8fd6c0", "7fe6ffc0"]


def island_rock():
    """Stepped strata under a deck of radius 2.45; the origin is the deck's centre."""
    k = Cast()
    rng = Random(88)
    k.crease = .12            # Broken stone: every plane catches its own light.
    rows = [(2.40, -.08), (2.46, -.22), (2.24, -.46), (2.42, -.58), (2.02, -.98), (2.22, -1.10), (1.70, -1.52),
            (1.88, -1.64), (1.28, -2.06), (1.40, -2.18), (.80, -2.62), (.86, -2.74), (.30, -3.16), (0, -3.42)]
    count = 30
    rings = []
    for row, (r, h) in enumerate(rows):
        grow = min(1, row / 3)
        ring = []
        for i in range(count):
            a = (i + (row % 2) * .5 * grow) * tau / count
            d = lathe_dir(a)
            q = r * (1 + grow * (.20 * n3((d.x * 1.7, h * .5, d.z * 1.7)) + .17 * n3((d.x * 6, h * 1.6, d.z * 6))))
            ring.append(d * q + Y * (h + grow * .30 * n3((d.x * 2.6, h, d.z * 2.6), 1, 4)))
        rings.append(ring)
    def strata(p):
        band = .5 + .5 * sin(p.y * 5.2 + 1.8 * n3(p, .8))
        shade = blend(ROCK[0], ROCK[2], band + .5 * n3(p, 2.2))
        return blend(shade, ROCK[1], max(0, -p.y - 1.2) * .32)
    faces = [tuple(range(count))]
    for row in range(len(rings) - 2):
        lo, hi = row * count, (row + 1) * count
        for i in range(count):
            j = (i + 1) % count
            faces += ([(lo + i, lo + j, hi + j), (lo + i, hi + j, hi + i)] if i % 2 else
                      [(lo + i, lo + j, hi + i), (lo + j, hi + j, hi + i)])
    last, tip = (len(rings) - 2) * count, (len(rings) - 1) * count
    faces += [(last + i, last + (i + 1) % count, tip) for i in range(count)]
    k.add([p for ring in rings[:-1] for p in ring] + [rings[-1][0]], faces, strata)
    # Boulders on the ledges.
    for n in range(12):
        a = n * tau / 12 + rng.uniform(-.15, .15)
        r, h = rows[rng.choice((3, 5, 7))]
        c = lathe_dir(a) * r * .93 + Y * (h - .05)
        size = rng.uniform(.20, .34)
        blob = []
        for j in range(1, 5):
            b = j * pi / 5
            blob.append([c + Vector((sin(b) * cos(i * tau / 8) * 1.2, cos(b) * .62, sin(b) * sin(i * tau / 8)))
                         * size * (1 + .5 * n3((i * .9, j * .8, n))) for i in range(8)])
        k.loft(blob, strata, False)
    # Geodes: every crystal starts inside the rock and leans out of it.
    for n in range(17):
        a = n * 2.39996 + .3
        row = (3, 7, 5, 9, 5, 3, 7, 11)[n % 8]
        here = rings[row][int(a / tau * count) % count]
        out = Vector((here.x, 0, here.z)).normalized()
        lean = (out - Y * .75).normalized()
        for c in range(rng.randint(3, 5)):
            d = (lean + Vector((rng.uniform(-.55, .55), rng.uniform(-.35, .25), rng.uniform(-.55, .55)))).normalized()
            length = rng.uniform(.30, .62) * (1.3 if c == 0 else .8)
            k.gem(here - out * .17 + Vector((d.x, d.y, d.z)) * .02, d, length, length * .17, GEMS[(n + (c > 2)) % 3])
    k.gem((0, -3.22, 0), -Y, .55, .13, GEMS[0])
    return k


def island_garden():
    """What stands on the rock: moss, gilt rim, trailing vines and the armillary."""
    k = Cast()
    rng = Random(61)
    def moss(p):
        return blend("245f5522", "5fa06a22", .45 + .9 * n3(p, 1.9) + .3 * n3(p, 6))
    rings = []
    for r, h in ((2.38, .035), (2.0, .055), (1.5, .085), (1.0, .11), (.45, .12)):
        rings.append([lathe_dir(i * tau / 36) * r + Y * (h + .035 * n3((r * cos(i * tau / 36), 0, r * sin(i * tau / 36)), 1.7))
                      for i in range(36)])
    for a, b in zip(rings, rings[1:]):
        k.loft([a, b], moss, True, caps=False)
    k.rev((0, 0, 0), [(2.36, -.16), (2.47, -.15), (2.49, -.13), (2.46, -.10), (2.46, -.04), (2.50, -.02), (2.51, .015),
                      (2.48, .045), (2.39, .05), (2.36, .03)],
          [BRASS, EDGE, BRASS, ENAMEL, BRASS, EDGE, BRASS, EDGE, BRASS, INK], 72, loop=True)
    for i in range(24):
        k.globe(lathe_dir(i * tau / 24) * 2.462 - Y * .07, .021, MILK, 6, 4)
    for n in range(70):       # Grass and small stars of blossom between the lotuses.
        a, r = rng.uniform(0, tau), rng.uniform(.62, 2.25)
        root = lathe_dir(a) * r + Y * .05
        for b in range(3):
            d = lathe_dir(rng.uniform(0, tau))
            h = rng.uniform(.10, .22)
            w = Vector((-d.z, 0, d.x)) * .013
            k.petal([root - w, root + w, root + d * h * .45 + Y * h], "4f9a5d22", [(Y + d * .4).normalized()] * 3)
        if n % 4 == 0:
            head = root + Y * .15
            for p in range(5):
                d = lathe_dir(p * tau / 5 + n)
                w = Vector((-d.z, 0, d.x)) * .022
                k.petal([head, head + d * .035 + w + Y * .012, head + d * .062 + Y * .02, head + d * .035 - w + Y * .012],
                        ("ffd9efc0", "d8baffc0")[n % 8 == 0], [Y] * 4)
    for n in range(15):       # Vines trail from under the rim, hugging the rock.
        a = n * tau / 15 + rng.uniform(-.1, .1)
        d = lathe_dir(a)
        drop = rng.uniform(.45, 1.15)
        path = [d * (2.47 + .05 * sin(j * 1.4 + n) + (.03 if j else 0)) + Y * (-.12 - drop * j / 5)
                + Vector((-d.z, 0, d.x)) * .05 * sin(j * 1.1 + n * 2) for j in range(6)]
        k.curve(path, [.018, .016, .014, .012, .009, .005], "3f7a4c22", 4)
        for j in range(1, 6):
            side = Vector((-d.z, 0, d.x)) * (1 if j % 2 else -1)
            q = (d * .5 + side - Y * .4).normalized()
            w = Y * .035
            k.petal([path[j], path[j] + q * .06 + w, path[j] + q * .13, path[j] + q * .06 - w], "4f9a5d22", [d] * 4)
    # Turned stand.
    k.rev((0, 0, 0), [(.46, .06), (.46, .17), (.43, .195), (.36, .205), (.34, .25), (.22, .30), (.17, .36),
                      (.145, .55), (.16, .72), (.20, .745), (.20, .78), (.165, .80), (.20, .84), (.29, .90),
                      (.31, .92), (.31, .95), (.28, .965), (0, .97)],
          [ENAMEL, EDGE, BRASS, ENAMEL, BRASS, BRASS, EDGE, PEARL, ENAMEL, EDGE, BRASS, EDGE, BRASS, BRASS, EDGE,
           BRASS, INK], 32)
    heart = Vector((0, 2.31, 0))
    # Four arms cradle a fixed horizon; inside it the sphere stands on its pole.
    for i in range(4):
        d = lathe_dir((i + .5) * tau / 4)
        k.curve([d * r + Y * y for r, y in ((.22, .955), (.62, 1.05), (1.02, 1.36), (1.27, 1.80), (1.34, 2.27))],
                [.030, .028, .026, .024, .022], BRASS, 6)
        k.globe(d * 1.34 + Y * 2.31, .050, EDGE, 10, 6)
    k.band(heart, 1.325, .105, .045, BRASS, count=72)
    k.band(heart + Y * .024, 1.325, .050, .008, INK, count=72)
    for i in range(36):
        d = lathe_dir(i * tau / 36)
        w = Vector((-d.z, 0, d.x)) * (.010 if i % 3 else .018)
        p = heart + Y * .0285 + d * 1.325
        k.petal([p - d * .021 - w, p + d * .021 - w, p + d * .021 + w, p - d * .021 + w], EDGE, [Y] * 4)
    pole = Vector((.34, .94, 0)).normalized()
    u, v = Z, pole.cross(Z)
    for i in range(3):
        a = i * pi / 3
        k.band(heart, 1.16, .030, .040, BRASS if i else EDGE, u * cos(a) + v * sin(a), 56)
    k.band(heart, 1.175, .030, .105, BRASS, pole, 64)
    for s in SIDES:
        k.hoop(heart + pole * s * .55, 1.018, .013, BRASS, pole, 48, 5)
    k.band(heart, 1.125, .022, .070, AGED, (pole + u * .43).normalized(), 64)
    k.rod(heart - pole * 1.235, heart + pole * 1.27, .016, EDGE, count=8)
    k.rev(heart, [(.030, 1.17), (.044, 1.20), (.030, 1.24), (.014, 1.27), (0, 1.40)], [EDGE, BRASS, EDGE, BRASS], 10, pole)
    k.rod((0, .96, 0), heart - pole * 1.19, .045, BRASS, .034, 10)
    k.globe(heart, .235, "ffc566c0", 20, 12)
    for i in range(12):
        d = u * cos(i * tau / 12) + v * sin(i * tau / 12)
        k.rod(heart + d * .225, heart + d * (.42 if i % 2 else .34), .026, EDGE, .003, 5)
    return k


# ------------------------------------------------------------ eclipse crank

def crank():
    """Origin on the moon's bearing. Facing +Z, the post drops to the floor."""
    k = Cast()
    top, joint, pivot = Vector((0, 0, 0)), Vector((-.37, -1.06, 0)), Vector((-1.76, -1.59, 0))
    def cap(p, r, back):
        k.rev(p, [(r * .62, back), (r * .62, -.075), (r * .90, -.068), (r, -.050), (r, .085), (r * .955, .108),
                  (r * .86, .116), (r * .80, .098), (r * .58, .098), (r * .54, .122), (r * .46, .140), (r * .24, .168),
                  (r * .20, .190), (0, .198)],
              [COPPER, BRASS, EDGE, BRASS, EDGE, BRASS, EDGE, INK, BRASS, EDGE, BRASS, COPPER, EDGE], 40, Z)
        for i in range(8):
            a = i * tau / 8 + .2
            k.rev(p + (X * cos(a) + Y * sin(a)) * r * .69 + Z * .094, [(r * .062, 0), (r * .055, .014), (0, .020)],
                  [EDGE, EDGE], 8, Z)
    cap(top, .255, -.60)
    cap(joint, .235, -.13)
    cap(pivot, .225, -.16)

    def arm(a, b, z, w0, w1):
        d = (b - a).normalized()
        n = Vector((-d.y, d.x, 0))
        length = (b - a).length
        def outline(shrink):
            pts = []
            for t in (0, .22, .5, .78, 1):   # Waisted web between two eyes.
                w = (w0 + (w1 - w0) * t) * (1 - .24 * sin(pi * t)) - shrink
                pts.append((t * length, w))
            return [(x, -w) for x, w in pts] + [(x, w) for x, w in reversed(pts)]
        def ring(shrink, h):
            return [a + d * x + n * y + Z * (z + h) for x, y in outline(shrink)]
        k.loft([ring(.014, -.040), ring(0, -.028), ring(0, .028), ring(.014, .040)], BRASS)
        # Raised edge fillets with an enamel channel between.
        k.loft([ring(.040, .036), ring(.040, .0445)], ENAMEL)
        for s in SIDES:
            line = [a + d * x + n * (s * (w - .029)) + Z * (z + .043) for x, w in outline(0)[5:]]
            k.curve(line, .010, EDGE, 6)
        k.curve([a + d * length * t + Z * (z + .046) for t in (.05, .95)], .008, EDGE, 6)
    arm(top, joint, .028, .098, .086)
    arm(joint, pivot, -.034, .086, .098)
    # A slim fluted standard, clear of the library's clock arch beside it.
    foot = -(5.24 - .42)
    k.rev((pivot.x, foot, 0), [(.165, -.02), (.165, .07), (.150, .09), (.128, .10), (.128, .52), (.142, .535), (.142, .575),
                              (.124, .59), (.112, .63)],
          [INK, BRASS, EDGE, ENAMEL, BRASS, EDGE, BRASS, EDGE], 24)
    h = -1.59 - foot
    k.rev((pivot.x, foot, 0), [(.106, .61), (.100, 1.6), (.090, h - .44)], ENAMEL, 40,
          flute=lambda a, row: .006 * cos(10 * a))
    k.rev((pivot.x, foot, 0), [(.095, h - .46), (.115, h - .45), (.115, h - .41), (.095, h - .395), (.092, h - .33),
                              (.120, h - .25), (.128, h - .22), (.110, h - .10), (.085, h)],
          [BRASS, EDGE, BRASS, COPPER, BRASS, EDGE, BRASS, COPPER], 24)
    return k


def main():
    if bpy.app.version[:2] != (5, 3):
        raise RuntimeError(f"Expected Blender 5.3, got {bpy.app.version_string}")
    wanted = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else None
    go = lambda stem: wanted is None or stem in wanted
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    if go("orbital_balustrade"):
        post, lamp = ((-.09, .13, -.09), (.09, .92, .09)), ((-.15, .90, -.15), (.15, 1.36, .15))
        ship("orbital_balustrade", {
            "PostGold": rail_post(BRASS, EDGE), "PostIce": rail_post(PEARL, "f2f8f822"),
            "LampGold": rail_lamp(OPAL_WARM, BRASS), "LampIce": rail_lamp(OPAL_ICE, STEEL)},
            {"PostGold": post, "PostIce": post, "LampGold": lamp, "LampIce": lamp})
    if go("orbital_lectern"):
        # Inside the 1.36 x 1.14 m stop box round the column.
        room = ((-.68, -.33, -.57), (.68, 2.15, .57))
        ship("orbital_lectern", {"LecternIce": lectern(ICE, OPAL_ICE), "LecternHoney": lectern(HONEY, "ffd99ac0"),
                                 "LecternOrchid": lectern(ORCHID, OPAL_ROSE)},
             {name: room for name in ("LecternIce", "LecternHoney", "LecternOrchid")})
    if go("orbital_garden"):
        ship("orbital_garden", {"FountainPedestal": pedestal(), "TeaPavilion": pavilion(), "Wisteria": wisteria(),
                                "IslandRock": island_rock(), "IslandGarden": island_garden()},
             {"FountainPedestal": ((-.25, -1.42, -.25), (.25, -.08, .25)),
              "TeaPavilion": ((-4.2, -.11, -4.2), (4.2, 7.05, 4.2)),
              "Wisteria": ((-2.7, -.81, -2.4), (2.7, 6.1, 2.9)),
              "IslandRock": ((-2.9, -3.9, -2.9), (2.9, 0, 2.9)),
              "IslandGarden": ((-2.75, -1.6, -2.75), (2.75, 3.8, 2.75))})
    if go("orbital_crank"):
        ship("orbital_crank", {"EclipseCrank": crank()}, {"EclipseCrank": ((-2.03, -4.85, -.61), (.27, .27, .21))})


if __name__ == "__main__":
    main()
