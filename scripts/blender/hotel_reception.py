"""Build the hotel reception desk, with its guest side facing Godot +Z."""

from math import pi

import bpy

from prop_mesh import active, box, cylinder, lathe, material, merge, point, tube_ring
from service_props import tube


UP = (0, 1, 0)
FRONT = (0, 0, 1)
SIDE = (1, 0, 0)
COUNTER_HEIGHT = 1.39


def room_number(number, center, ink):
    digits = bpy.data.curves.new(f"Room {number} digits", type="FONT")
    digits.body = str(number)
    digits.align_x = "CENTER"
    digits.align_y = "CENTER"
    digits.size = 0.058
    digits.resolution_u = 2
    digits.materials.append(ink)
    obj = bpy.data.objects.new(digits.name, digits)
    bpy.context.collection.objects.link(obj)
    obj.location = point(center)
    obj.rotation_euler.x = pi / 2
    active(obj)
    bpy.ops.object.convert(target="MESH")


def cabinet(f):
    box("Rounded walnut plinth", (0, 0.068, 0), (3.97, 0.136, 1.24), f["dark_wood"], 0.060)
    box("Recessed toe kick", (0, 0.171, 0), (3.78, 0.12, 1.10), f["dark_wood"], 0.039)
    box("Walnut carcass", (0, 0.727, 0), (4.00, 1.10, 1.24), f["walnut"], 0.106)

    for x in (-1.245, 0, 1.245):
        box("Dark panel reveal", (x, 0.727, 0.621), (1.18, 0.86, 0.046), f["dark_wood"], 0.020)
        box("Teal raised panel", (x, 0.727, 0.647), (1.095, 0.773, 0.044), f["teal"], 0.020)
        box("Teal panel field", (x, 0.727, 0.667), (0.96, 0.635, 0.036), f["teal_light"], 0.017)
        for y in (0.468, 0.986):
            box("Panel brass pinstripe", (x, y, 0.686), (0.82, 0.012, 0.007), f["brass"], 0.003)
    for side in (-1, 1):
        for offset in (0.000, 0.035, 0.070):
            box("Fluted end stile", (side * (1.813 + offset), 0.721, 0.622),
                (0.024, 0.833, 0.033), f["wood_trim"], 0.010)
        box("Side panel reveal", (side * 2.003, 0.729, 0), (0.036, 0.835, 0.90), f["dark_wood"], 0.016)
        box("Side teal panel", (side * 2.019, 0.729, 0), (0.035, 0.746, 0.811), f["teal"], 0.016)

    box("Walnut foot rail", (0, 0.252, 0.624), (3.77, 0.085, 0.086), f["wood_trim"], 0.029)
    box("Foot rail brass inlay", (0, 0.253, 0.668), (3.64, 0.024, 0.013), f["brass"], 0.005)
    box("Counter edge brass molding", (0, 1.253, 0), (4.04, 0.074, 1.32), f["brass"], 0.035)
    box("Rounded walnut counter", (0, COUNTER_HEIGHT - 0.059, 0),
        (4.12, 0.118, 1.41), f["wood_trim"], 0.055)
    box("Counter front brass inlay", (0, 1.329, 0.705), (3.93, 0.018, 0.010), f["brass"], 0.004)


def key_rack(f):
    bays = 8
    pitch = 0.48
    shelf_heights = (1.433, 1.739, 2.045)
    box("Rack support ledge", (0, 1.373, -0.806), (3.96, 0.087, 0.557), f["walnut"], 0.033)
    box("Recessed teal pocket backing", (0, 1.914, -1.067), (3.90, 0.96, 0.037), f["teal"], 0.012)
    box("Rounded walnut cornice", (0, 2.388, -0.968), (4.02, 0.079, 0.234), f["wood_trim"], 0.035)
    box("Rack cornice brass inlay", (0, 2.353, -0.857), (3.89, 0.023, 0.025), f["brass"], 0.009)

    for column in range(bays + 1):
        x = (column - bays / 2) * pitch
        edge = column in (0, bays)
        box("Rack end stile" if edge else "Rack divider", (x, 1.893, -0.977),
            (0.082 if edge else 0.044, 0.924, 0.218), f["walnut"], 0.019)

    for row, y in enumerate(shelf_heights):
        box("Walnut shelf", (0, y, -0.974), (3.92, 0.045, 0.224), f["wood_trim"], 0.015)
        # Number from the bottom floor up, and from the guest's left to right.
        label_y = y + 0.022 if row == 0 else y
        for column in range(bays):
            x = (column - (bays - 1) / 2) * pitch
            number = (row + 1) * 100 + column + 1
            tag_x, tag_y, width = x, label_y, 0.194
            if number == 102:
                # The bell hides the shelf lip. Clip this slip to the inside
                # of its own right stile, high enough to read over the plunger.
                tag_x, tag_y, width = x + 0.116, 1.605, 0.172
                box("102 return clip", (x + 0.207, tag_y, -0.888),
                    (0.066, 0.036, 0.066), f["brass"], 0.0)
            box("Room number brass holder", (tag_x, tag_y, -0.855), (width, 0.065, 0.023), f["brass"], 0.0)
            box("Ivory room number slip", (tag_x, tag_y, -0.842), (0.155, 0.050, 0.005), f["cream"], 0.0)
            room_number(number, (tag_x, tag_y, -0.838), f["ink"])

            hook_y = y + 0.222
            cylinder("Brass key peg", (x, hook_y, -1.027), FRONT, 0.013, 0.045, f["brass"], 10, rounded=False)
            if (row + 2 * column) % 7 in (0, 3):
                continue
            tube_ring("Key split ring", (x, hook_y - 0.021, -1.007), FRONT,
                      0.024, 0.005, f["brass"], 12, 4)
            box("Key shank", (x + 0.025, hook_y - 0.073, -1.003), (0.020, 0.080, 0.010), f["brass"], 0.0)
            box("Key bit", (x + 0.034, hook_y - 0.104, -1.003), (0.028, 0.017, 0.010), f["brass"], 0.0)
            tag_finish = f["coral"] if (row + column) % 3 == 0 else f["cream"]
            tag = box("Rounded enamel key fob", (x - 0.020, hook_y - 0.095, -0.999),
                      (0.083, 0.124, 0.021), tag_finish, 0.010)
            tag.rotation_euler.y = -0.17 if column % 2 else 0.12
            cylinder("Fob eyelet", (x - 0.014, hook_y - 0.048, -0.991), FRONT,
                     0.011, 0.022, f["brass"], 10, rounded=False)


def countertop_fixtures(f):
    lamp = (0.86, COUNTER_HEIGHT, 0.008)
    lathe("Lamp stepped foot", lamp, UP,
          [(0.001, 0.002), (0.204, 0.002), (0.215, 0.017), (0.215, 0.039),
           (0.199, 0.055), (0.113, 0.082), (0.050, 0.082), (0.001, 0.066)], f["brass"])
    tube_ring("Lamp base enamel inlay", (0.86, 1.433, 0.008), UP, 0.208, 0.008, f["teal"])
    stem = [(0.86, 1.461, 0.008), (0.86, 1.612, 0.008), (0.88, 1.733, 0.012),
            (0.931, 1.844, 0.033), (1.026, 1.925, 0.068), (1.124, 1.949, 0.090)]
    tube("Bent brass lamp stem", stem, [0.027] * len(stem), SIDE, f["brass"], sides=12)

    shade = (1.12, 1.880, 0.09)
    # A rolled rim and a hollow painted shade leave the warm diffuser visible from below.
    lathe("Spun teal lamp shade", shade, UP,
          [(0.328, 0.005), (0.344, 0.010), (0.349, 0.029), (0.328, 0.060),
           (0.278, 0.112), (0.198, 0.168), (0.114, 0.194), (0.053, 0.195),
           (0.053, 0.177), (0.112, 0.176), (0.190, 0.150), (0.263, 0.099),
           (0.308, 0.051), (0.327, 0.022)], f["teal_light"], 40)
    tube_ring("Lamp shade brass rim", (shade[0], 1.901, shade[2]), UP, 0.343, 0.011, f["brass"])
    cylinder("Ivory lamp diffuser", (shade[0], 1.938, shade[2]), UP, 0.274, 0.025, f["diffuser"], 40)
    cylinder("Lamp finial", (shade[0], 2.085, shade[2]), UP, 0.055, 0.051, f["brass"])

    bell = (-1.22, COUNTER_HEIGHT, 0.376)
    lathe("Service bell walnut base", bell, UP,
          [(0.001, 0.0), (0.121, 0.0), (0.142, 0.011), (0.143, 0.023),
           (0.136, 0.033), (0.113, 0.046), (0.001, 0.046)], f["dark_wood"], 28)
    lathe("Service bell brass dome", bell, UP,
          [(0.118, 0.041), (0.131, 0.045), (0.133, 0.060), (0.125, 0.083),
           (0.104, 0.110), (0.073, 0.130), (0.040, 0.141), (0.014, 0.144),
           (0.014, 0.131), (0.075, 0.116), (0.111, 0.086), (0.118, 0.063)], f["brass"], 32)
    cylinder("Service bell plunger stem", (bell[0], 1.546, bell[2]), UP, 0.012, 0.042, f["brass"], 12)
    cylinder("Service bell button", (bell[0], 1.569, bell[2]), UP, 0.032, 0.019, f["brass"], 24)


def hotel_reception():
    """Return one merged mesh at the floor datum for placement at (-4.65, 0, -8.75)."""
    existing = set(bpy.context.scene.objects)
    f = {
        "dark_wood": material("Walnut end grain", "442a23", 0.0, 0.58),
        "walnut": material("Warm walnut", "784a37", 0.0, 0.48),
        "wood_trim": material("Polished walnut molding", "9a6246", 0.0, 0.36),
        "teal": material("Petrol teal lacquer", "245659", 0.06, 0.48),
        "teal_light": material("Glazed teal", "327774", 0.10, 0.37),
        "brass": material("Satin hotel brass", "d9ab66", 0.38, 0.37),
        "cream": material("Warm ivory", "f0d8b0", 0.0, 0.57),
        "ink": material("Dark room number ink", "233138", 0.0, 0.68),
        "coral": material("Coral key enamel", "d36953", 0.1, 0.42),
        "diffuser": material("Warm lamp glass", "ffe7ab", 0.0, 0.39, 0.45),
    }
    cabinet(f)
    key_rack(f)
    countertop_fixtures(f)
    return merge("HotelReception", [obj for obj in bpy.context.scene.objects if obj not in existing])
