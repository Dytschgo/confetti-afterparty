"""Draw the small Afterglow controls that Godot needs as pictures.

python -I ui/art/tools/draw_controls.py
"""
import pathlib

from PIL import Image, ImageDraw, ImageFilter

OUT = pathlib.Path(__file__).resolve().parents[1]
K = 6  # Drawn this much larger, then reduced.


def canvas(w, h):
    image = Image.new("RGBA", (w * K, h * K), (0, 0, 0, 0))
    return image, ImageDraw.Draw(image)


def ramp(size, top, bottom):
    strip = Image.new("RGBA", (1, 64))
    for y in range(64):
        strip.putpixel((0, y), tuple(round(a + (b - a) * y / 63) for a, b in zip(top, bottom)))
    return strip.resize(size, Image.BICUBIC)


def pill(image, box, top, bottom, line, width):
    x0, y0, x1, y1 = [v * K for v in box]
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((x0, y0, x1, y1), (y1 - y0) / 2, fill=255)
    face = ramp((round(x1 - x0), round(y1 - y0)), top, bottom)
    layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
    layer.paste(face, (round(x0), round(y0)))
    image.paste(layer, (0, 0), mask)
    ImageDraw.Draw(image).rounded_rectangle((x0, y0, x1, y1), (y1 - y0) / 2, outline=line, width=round(width * K))


def glow(image, box, tint, soft):
    layer = Image.new("RGBA", image.size, tint[:3] + (0,))
    ImageDraw.Draw(layer).ellipse([v * K for v in box], fill=tint)
    return Image.alpha_composite(layer.filter(ImageFilter.GaussianBlur(soft * K)), image)


def save(image, name, w, h):
    # Reduce with premultiplied alpha, so edges keep their colour.
    image.convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA").save(OUT / f"{name}.png", optimize=True)


def main():
    image, _ = canvas(56, 56)
    pill(image, (9, 9, 47, 47), (232, 255, 249, 255), (72, 221, 203, 255), (255, 255, 255, 255), 2)
    pill(image, (22, 22, 34, 34), (2, 32, 38, 255), (4, 64, 68, 255), (2, 40, 46, 255), 1)
    save(glow(image, (6, 6, 50, 50), (6, 234, 210, 150), 3), "slider_thumb", 56, 56)
    for on in (True, False):
        image, _ = canvas(112, 56)
        if on:
            pill(image, (6, 8, 106, 48), (12, 150, 138, 255), (4, 92, 88, 255), (105, 255, 225, 255), 2.4)
            pill(image, (70, 12, 102, 44), (255, 255, 255, 255), (170, 255, 240, 255), (255, 255, 255, 255), 1)
        else:
            pill(image, (6, 8, 106, 48), (2, 14, 19, 255), (7, 34, 42, 255), (100, 155, 151, 255), 2.4)
            pill(image, (10, 12, 42, 44), (159, 189, 198, 255), (98, 134, 146, 255), (198, 220, 226, 255), 1)
        save(image, "toggle_on" if on else "toggle_off", 112, 56)
    image, draw = canvas(36, 32)
    draw.polygon([(18 * K, 2 * K), (33 * K, 28 * K), (3 * K, 28 * K)], fill=(255, 193, 70, 255))
    save(image, "progress_tick", 36, 32)


main()
