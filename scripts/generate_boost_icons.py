from __future__ import annotations

"""Generate the five crisp, metallic boost HUD medallions."""

from pathlib import Path
import math

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "art" / "boosts"
SCALE = 4
SIZE = 256 * SCALE
INK = (21, 25, 26, 255)
GOLD = (255, 245, 219, 255)
MID_GOLD = (228, 171, 88, 255)
DEEP_GOLD = (140, 94, 36, 255)
TEAL = (16, 44, 57, 255)


def xy(points):
    return [(round(x * SCALE), round(y * SCALE)) for x, y in points]


def width(value):
    return max(1, round(value * SCALE))


def vertical_gradient(top, bottom):
    image = Image.new("RGBA", (SIZE, SIZE))
    px = image.load()
    for y in range(SIZE):
        t = y / max(1, SIZE - 1)
        # A restrained center highlight gives enamel and metal a formed face.
        for x in range(SIZE):
            dx = (x - SIZE * 0.5) / SIZE
            glow = max(0.0, 1.0 - abs(dx) * 2.7) * 0.12
            tt = max(0.0, min(1.0, t - glow * (1 - t)))
            px[x, y] = tuple(round(top[i] * (1 - tt) + bottom[i] * tt) for i in range(3)) + (255,)
    return image


def masked_gradient(canvas, points, colors, outline=INK, stroke=2.4):
    mask = Image.new("L", canvas.size, 0)
    md = ImageDraw.Draw(mask)
    md.polygon(xy(points), fill=255)
    fill = vertical_gradient(colors[0], colors[1])
    canvas.alpha_composite(Image.composite(fill, Image.new("RGBA", canvas.size), mask))
    if outline:
        ImageDraw.Draw(canvas).line(xy(points + [points[0]]), fill=outline, width=width(stroke), joint="curve")


def line(canvas, points, color, stroke=2, joint="curve"):
    ImageDraw.Draw(canvas).line(xy(points), fill=color, width=width(stroke), joint=joint)


def ellipse(canvas, box, fill, outline=None, stroke=1):
    b = tuple(round(v * SCALE) for v in box)
    ImageDraw.Draw(canvas).ellipse(b, fill=fill, outline=outline, width=width(stroke))


def polyline_arc(canvas, cx, cy, r, start, end, color, stroke, steps=48):
    pts = []
    for i in range(steps + 1):
        a = math.radians(start + (end - start) * i / steps)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    line(canvas, pts, color, stroke)


def star_points(cx, cy, outer, inner, count=8, rotation=-90):
    pts = []
    for i in range(count * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(rotation + i * 180 / count)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def soft_glow(canvas, box, color, radius=16, alpha=110):
    glow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ellipse(glow, box, (*color, alpha))
    canvas.alpha_composite(glow.filter(ImageFilter.GaussianBlur(width(radius))))


def medal(kind_color):
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    # Soft colored aura stays inside the transparent canvas bounds.
    soft_glow(canvas, (39, 39, 217, 217), kind_color, 18, 56)
    draw = ImageDraw.Draw(canvas)
    # Octagonal outer bezel, beveled light face, then recessed midnight enamel.
    outer = [(128 + math.cos(math.radians(-90 + i * 45)) * 106,
              128 + math.sin(math.radians(-90 + i * 45)) * 106) for i in range(8)]
    draw.polygon(xy(outer), fill=DEEP_GOLD, outline=INK, width=width(3))
    inner_rim = [(128 + math.cos(math.radians(-90 + i * 45)) * 99,
                  128 + math.sin(math.radians(-90 + i * 45)) * 99) for i in range(8)]
    masked_gradient(canvas, inner_rim, [(255, 245, 219), (197, 137, 57)], stroke=2.5)
    inner = [(128 + math.cos(math.radians(-90 + i * 45)) * 89,
              128 + math.sin(math.radians(-90 + i * 45)) * 89) for i in range(8)]
    masked_gradient(canvas, inner, [(26, 66, 78), (10, 31, 42)], outline=(11, 24, 29, 255), stroke=2)
    # Engraved fine rings and four small brass studs establish scale and finish.
    draw = ImageDraw.Draw(canvas)
    draw.ellipse((width(47), width(47), width(209), width(209)), outline=(70, 117, 126, 170), width=width(1))
    draw.ellipse((width(51), width(51), width(205), width(205)), outline=(228, 171, 88, 185), width=width(1))
    for a in [-135, -45, 45, 135]:
        rad = math.radians(a)
        x, y = 128 + math.cos(rad) * 95, 128 + math.sin(rad) * 95
        ellipse(canvas, (x - 3.2, y - 3.2, x + 3.2, y + 3.2), (21, 25, 26, 255), (255, 239, 194, 255), 1.1)
    # One restrained top glint gives the rim a polished bevel.
    line(canvas, [(91, 32), (128, 22), (165, 32)], (255, 250, 230, 210), 1.4)
    return canvas


def speed(canvas):
    amber = (255, 171, 53)
    soft_glow(canvas, (67, 79, 190, 177), amber, 10, 115)
    # Two swept, right-facing chevrons share a crisp dark ink silhouette.
    masked_gradient(canvas, [(52, 86), (105, 86), (94, 69), (179, 105), (105, 128), (115, 111), (52, 111)],
                    [(255, 243, 165), (255, 138, 28)], stroke=3)
    masked_gradient(canvas, [(52, 128), (105, 128), (94, 111), (179, 147), (105, 170), (115, 153), (52, 153)],
                    [(255, 238, 149), (240, 116, 24)], stroke=3)
    line(canvas, [(61, 91), (99, 91), (161, 106)], (255, 255, 222, 235), 2.0)
    line(canvas, [(61, 133), (99, 133), (161, 148)], (255, 250, 206, 220), 1.8)


def reach(canvas):
    mint = (113, 231, 162)
    soft_glow(canvas, (69, 68, 187, 190), mint, 12, 105)
    # Broad emerald sweep arcs open around a botanical fan leaf.
    for r, a0, a1, w in [(68, 207, 333, 5.2), (53, 213, 327, 4.0), (38, 222, 318, 3.0)]:
        polyline_arc(canvas, 128, 142, r, a0, a1, (49, 184, 119, 255), w)
        polyline_arc(canvas, 128, 139, r, a0 + 2, a1 - 3, (217, 255, 236, 255), 1.3)
    # Stem and three asymmetric leaves, outlined for small-size legibility.
    masked_gradient(canvas, [(124, 156), (132, 156), (136, 98), (130, 89)], [(224, 255, 232), (58, 203, 129)], stroke=2.6)
    leaves = [
        [(129, 134), (108, 127), (94, 105), (117, 110), (132, 126)],
        [(132, 120), (145, 99), (166, 91), (158, 113), (137, 129)],
        [(128, 149), (108, 145), (92, 130), (115, 133), (130, 141)],
    ]
    for pts in leaves:
        masked_gradient(canvas, pts, [(222, 255, 236), (66, 208, 132)], stroke=2.6)
        line(canvas, [pts[0], pts[2]], (234, 255, 242, 240), 1.25)
    ellipse(canvas, (122, 149, 134, 161), (255, 239, 190, 255), INK, 1.5)


def power(canvas):
    cyan = (57, 244, 206)
    soft_glow(canvas, (65, 65, 191, 191), cyan, 12, 110)
    # Cyclonic twin turbine blades curl around an opal central axle.
    for rotation in (0, 180):
        pts = []
        for i in range(36):
            a = math.radians(rotation + i * 10)
            t = i / 35
            r = 10 + 58 * t
            # Curl the broad outer vane inward at the tip.
            pts.append((128 + math.cos(a + t * 0.8) * r, 128 + math.sin(a + t * 0.8) * r))
        line(canvas, pts, (9, 23, 30, 255), 12)
        line(canvas, pts, (57, 244, 206, 255), 8.2)
        line(canvas, pts[:25], (224, 255, 255, 250), 2.1)
    # Inward-pointing enamel fins make the pull direction unmistakable.
    for a in [30, 150, 210, 330]:
        rad = math.radians(a)
        r1, r2 = 61, 43
        p1 = (128 + math.cos(rad - .18) * r1, 128 + math.sin(rad - .18) * r1)
        p2 = (128 + math.cos(rad + .18) * r1, 128 + math.sin(rad + .18) * r1)
        tip = (128 + math.cos(rad + math.pi) * 8, 128 + math.sin(rad + math.pi) * 8)
        masked_gradient(canvas, [p1, p2, tip], [(220, 255, 255), (46, 203, 186)], stroke=2.1)
    ellipse(canvas, (111, 111, 145, 145), (229, 255, 255, 255), INK, 3)
    ellipse(canvas, (119, 119, 137, 137), (57, 244, 206, 255), (255, 255, 255, 255), 1.5)


def venue(canvas):
    cyan = (73, 222, 255)
    soft_glow(canvas, (67, 63, 190, 190), cyan, 13, 105)
    # Cyan octagonal crest with amber sunburst accents above and below.
    for a in range(0, 360, 45):
        rad = math.radians(a - 90)
        inner, outer = (128 + math.cos(rad) * 59, 126 + math.sin(rad) * 59), (128 + math.cos(rad) * 76, 126 + math.sin(rad) * 76)
        line(canvas, [inner, outer], (255, 190, 77, 255), 4.0)
        ellipse(canvas, (outer[0] - 2.1, outer[1] - 2.1, outer[0] + 2.1, outer[1] + 2.1), (255, 239, 183, 255), INK, .8)
    crest = [(128, 66), (174, 82), (174, 126), (158, 166), (128, 190), (98, 166), (82, 126), (82, 82)]
    masked_gradient(canvas, crest, [(207, 250, 255), (31, 159, 198)], stroke=3.6)
    # Sunburst diamond and paired chevrons: an unmistakable combined boost crest.
    masked_gradient(canvas, star_points(128, 112, 32, 15, 8, -90), [(255, 248, 195), (255, 167, 48)], stroke=2.8)
    masked_gradient(canvas, [(96, 130), (128, 150), (160, 130), (151, 151), (128, 169), (105, 151)],
                    [(227, 255, 255), (51, 202, 226)], stroke=2.5)
    line(canvas, [(102, 88), (128, 78), (154, 88)], (255, 255, 238, 245), 2)
    ellipse(canvas, (122, 106, 134, 118), (255, 255, 234, 255), INK, 1)


def all_stats(canvas):
    gold = (255, 225, 119)
    soft_glow(canvas, (59, 59, 197, 197), gold, 17, 120)
    # Layered royal starburst: gold crown, opal rays, and a faceted center jewel.
    rays = star_points(128, 125, 75, 57, 12, -90)
    masked_gradient(canvas, rays, [(255, 251, 199), (236, 166, 43)], stroke=3.5)
    inner = star_points(128, 123, 54, 31, 8, -90)
    masked_gradient(canvas, inner, [(211, 255, 244), (69, 208, 198)], stroke=2.8)
    # Crown points form a clear royal silhouette across the lower half.
    crown = [(77, 128), (91, 155), (102, 138), (119, 164), (137, 138), (155, 155), (179, 128),
             (170, 173), (159, 182), (97, 182), (86, 173)]
    masked_gradient(canvas, crown, [(255, 243, 183), (227, 147, 37)], stroke=3)
    line(canvas, [(94, 166), (128, 172), (163, 166)], (255, 255, 229, 255), 2)
    for x, y in [(91, 151), (119, 157), (155, 148)]:
        ellipse(canvas, (x - 4, y - 4, x + 4, y + 4), (153, 255, 240, 255), INK, 1)
    # Opal cabochon sits over the radiating facets.
    gem = [(128, 82), (151, 105), (143, 137), (128, 149), (113, 137), (105, 105)]
    masked_gradient(canvas, gem, [(255, 255, 241), (96, 232, 221)], stroke=3)
    line(canvas, [(128, 87), (128, 143)], (255, 255, 255, 225), 1.4)
    line(canvas, [(108, 106), (128, 115), (148, 106)], (255, 255, 255, 210), 1.2)


GENERATORS = {
    "boost_speed": (speed, (255, 171, 53)),
    "boost_reach": (reach, (113, 231, 162)),
    "boost_power": (power, (57, 244, 206)),
    "boost_venue": (venue, (73, 222, 255)),
    "boost_all": (all_stats, (255, 225, 119)),
}


def render(name, painter, glow_color):
    canvas = medal(glow_color)
    painter(canvas)
    canvas = canvas.resize((256, 256), Image.Resampling.LANCZOS)
    canvas.save(OUT / f"{name}.png", format="PNG", optimize=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (painter, color) in GENERATORS.items():
        render(name, painter, color)
        print(OUT / f"{name}.png")


if __name__ == "__main__":
    main()
