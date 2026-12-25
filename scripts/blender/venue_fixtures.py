"""Physical gate and light fixtures authored in Godot coordinates and meters."""

from math import cos, sin, tau

from prop_mesh import beam, box, cylinder, lathe, material, merge, tube_ring
from service_props import tube


UP = (0, 1, 0)
FORWARD = (0, 0, 1)


def room_gate():
    graphite = material("Graphite gate frame", "303d43", 0.24, 0.52)
    petrol = material("Petrol lacquer", "246064", 0.17, 0.37)
    inset = material("Dark petrol enamel", "194348", 0.14, 0.46)
    brass = material("Brushed gate brass", "d3a466", 0.39, 0.38)
    recess = material("Dark gate reveals", "18252b", 0.08, 0.66)

    frame = [
        box("Shadow behind door leaves", (0, 1.46, -0.055), (3.20, 2.92, 0.09), recess),
        box("Threshold", (0, 0.025, 0.081), (3.32, 0.05, 0.35), brass, 0.012),
        box("Main lintel", (0, 2.90, 0.075), (3.32, 0.22, 0.35), graphite),
        box("Crown molding", (0, 2.984, 0.13), (3.32, 0.072, 0.29), brass, 0.013),
        box("Inner lintel bead", (0, 2.838, 0.238), (3.04, 0.028, 0.032), brass, 0.007),
    ]
    for side in (-1, 1):
        frame.extend([
            box("Stepped jamb", (side * 1.568, 1.436, 0.075), (0.184, 2.812, 0.35), graphite),
            box("Jamb face", (side * 1.593, 1.436, 0.241), (0.081, 2.812, 0.059), brass, 0.012),
            box("Inner jamb bead", (side * 1.506, 1.436, 0.224), (0.031, 2.812, 0.040), brass, 0.007),
            box("Jamb foot", (side * 1.568, 0.122, 0.207), (0.167, 0.194, 0.122), brass, 0.015),
        ])
    merge("GateFrame", frame)

    for side, name in ((-1, "LeftDoor"), (1, "RightDoor")):
        center_x = side * 0.758
        leaf = [
            box("Lacquered door leaf", (center_x, 1.44, 0.083), (1.416, 2.75, 0.19), petrol, 0.033),
            box("Upper panel shadow", (center_x, 1.942, 0.182), (1.154, 1.40, 0.045), recess),
            box("Upper inset panel", (center_x, 1.942, 0.202), (1.084, 1.328, 0.031), inset),
            box("Lower panel shadow", (center_x, 0.505, 0.182), (1.154, 0.661, 0.045), recess),
            box("Lower inset panel", (center_x, 0.505, 0.202), (1.084, 0.594, 0.031), inset),
            box("Door bottom brass rail", (center_x, 0.129, 0.184), (1.190, 0.033, 0.033), brass, 0.008),
        ]
        for y, width in ((0.273, 0.67), (0.321, 0.81), (0.369, 0.95)):
            leaf.append(box("Stepped brass kick detail", (center_x, y, 0.222),
                            (width, 0.015, 0.014), brass, 0.004))
        for offset, height in ((-0.143, 0.671), (0, 0.831), (0.143, 0.671)):
            foot = (center_x + offset, 1.401, 0.224)
            shoulder = (center_x + offset, 1.401 + height - 0.11, 0.224)
            crown = (center_x + offset * 1.82, 1.401 + height, 0.224)
            leaf.extend([
                beam("Vertical brass inlay", foot, shoulder, 0.018, 0.016, brass),
                beam("Fanned brass inlay", shoulder, crown, 0.018, 0.016, brass),
            ])

        pull_x = side * 0.311
        leaf.append(box("Pull backplate", (pull_x, 1.147, 0.188), (0.124, 0.484, 0.047), brass, 0.016))
        for y in (0.976, 1.318):
            leaf.append(cylinder("Pull mount", (pull_x, y, 0.216), FORWARD, 0.033, 0.038, graphite, 16))
        path = [(pull_x, y, z) for y, z in ((0.976, 0.223), (1.006, 0.276), (1.039, 0.288),
                                                (1.255, 0.288), (1.288, 0.276), (1.318, 0.223))]
        leaf.append(tube("Rounded brass pull", path, [0.022] * len(path), (1, 0, 0), brass, sides=12))
        merge(name, leaf, origin=(side * 1.466, 0, 0.083))


def lobby_pendant():
    brass = material("Satin pendant brass", "d9ab63", 0.41, 0.34)
    bronze = material("Patinated bronze", "745b43", 0.34, 0.43)
    opal = material("Warm opal diffuser", "ffe2ad", 0, 0.34, 0.82)

    housing = [
        cylinder("Ceiling canopy", (0, 0.295, 0), UP, 0.22, 0.06, brass, 48),
        cylinder("Canopy shadow line", (0, 0.259, 0), UP, 0.165, 0.022, bronze, 48),
        cylinder("Suspension rod", (0, 0.185, 0), UP, 0.045, 0.164, brass, 24),
        cylinder("Upper dome", (0, 0.071, 0), UP, 0.31, 0.092, bronze, 48),
        cylinder("Stepped carrier", (0, 0.015, 0), UP, 0.50, 0.068, brass, 64),
        cylinder("Lower carrier", (0, -0.056, 0), UP, 0.75, 0.096, bronze, 64),
        lathe("Outer brass rim", (0, 0, 0), UP,
              [(0.745, -0.143), (0.873, -0.143), (0.900, -0.122), (0.900, -0.062),
               (0.871, -0.040), (0.745, -0.040)], brass, 96),
        tube_ring("Rim bead", (0, -0.135, 0), UP, 0.866, 0.013, bronze, 96, 8),
        tube_ring("Lower diffuser brass bead", (0, -0.255, 0), UP, 0.655, 0.015, brass, 96, 8),
        tube_ring("Inner diffuser brass bead", (0, -0.304, 0), UP, 0.390, 0.013, brass, 72, 8),
    ]
    for index in range(8):
        angle = index * tau / 8
        radial = (cos(angle), 0, sin(angle))
        housing.append(beam("Radial brass bracket", (0.48 * radial[0], -0.018, 0.48 * radial[2]),
                            (0.825 * radial[0], -0.057, 0.825 * radial[2]), 0.034, 0.042, brass))
    merge("PendantHousing", housing)

    diffuser = [
        lathe("Opal shoulder", (0, 0, 0), UP,
              [(0.56, -0.263), (0.644, -0.263), (0.740, -0.215), (0.785, -0.158),
               (0.785, -0.118), (0.56, -0.118)], opal, 96),
        cylinder("Opal belly", (0, -0.233, 0), UP, 0.650, 0.142, opal, 96),
        cylinder("Opal center", (0, -0.292, 0), UP, 0.393, 0.067, opal, 72),
    ]
    merge("OpalDiffuser", diffuser)


def neon_fixture():
    graphite = material("Graphite fixture housing", "26313b", 0.27, 0.47)
    brass = material("Antiqued brass fixture trim", "af8455", 0.41, 0.39)
    inset = material("Dark lens gasket", "17232a", 0.05, 0.68)
    neon = material("Neon diffuser", "75eee8", 0, 0.32, 1.15)

    housing = [
        box("Extruded housing", (0, 0, 0), (4.90, 0.15, 0.24), graphite, 0.046),
        box("Recessed lens channel", (0, -0.071, 0), (4.62, 0.057, 0.156), inset, 0.022),
    ]
    for x in (-2.323, 2.323):
        housing.append(box("Brass end collar", (x, -0.002, 0), (0.092, 0.153, 0.243), brass, 0.027))
    for x in (-1.605, 1.605):
        housing.append(box("Mounting clip", (x, 0.068, 0), (0.21, 0.055, 0.273), graphite, 0.015))
    for z in (-0.089, 0.089):
        housing.append(box("Brass lens trim", (0, -0.083, z), (4.574, 0.025, 0.027), brass, 0.009))
    merge("FixtureHousing", housing)

    box("LightLens", (0, -0.107, 0), (4.44, 0.070, 0.100), neon, 0.034)
