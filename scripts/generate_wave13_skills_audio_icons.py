from __future__ import annotations

"""Create Wave 13 skill medallions, mastered ElevenLabs SFX, and showcase."""

import json
import math
import re
import subprocess
import wave
from pathlib import Path
from urllib import error, request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
RATE = 44100
SCALE = 4
SIZE = 256
HI = SIZE * SCALE
INK = (12, 19, 27, 255)
GOLD = (255, 241, 199, 255)
MID = (217, 159, 67, 255)
DEEP = (103, 69, 34, 255)
CYAN = (82, 238, 244, 255)
MAGENTA = (242, 83, 211, 255)
EMERALD = (53, 222, 160, 255)


def p(x, y):
    return round(x * SCALE), round(y * SCALE)


def sw(value):
    return max(1, round(value * SCALE))


def line(im, points, color, width=2):
    ImageDraw.Draw(im).line([p(*point) for point in points], fill=color, width=sw(width), joint="curve")


def polygon(im, points, fill, outline=INK, width=2):
    ImageDraw.Draw(im).polygon([p(*point) for point in points], fill=fill, outline=outline, width=sw(width))


def ellipse(im, box, fill=None, outline=None, width=1):
    ImageDraw.Draw(im).ellipse(tuple(round(v * SCALE) for v in box), fill=fill, outline=outline, width=sw(width))


def glow(im, box, color, radius=12, alpha=150):
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ellipse(layer, box, (*color[:3], alpha))
    im.alpha_composite(layer.filter(ImageFilter.GaussianBlur(sw(radius))))


def arc(im, cx, cy, radius, start, end, color, width=2):
    pts = []
    for i in range(121):
        a = math.radians(start + (end - start) * i / 120)
        pts.append((cx + math.cos(a) * radius, cy + math.sin(a) * radius))
    line(im, pts, color, width)


def star(cx, cy, radius, inner, points=4, rotation=-90):
    return [(cx + math.cos(math.radians(rotation + i * 180 / points)) * (radius if i % 2 == 0 else inner),
             cy + math.sin(math.radians(rotation + i * 180 / points)) * (radius if i % 2 == 0 else inner))
            for i in range(points * 2)]


def medallion(accent):
    im = Image.new("RGBA", (HI, HI), (0, 0, 0, 0))
    glow(im, (34, 34, 222, 222), accent, 19, 68)
    for radius, fill, outline, width in [(106, DEEP, INK, 3), (99, GOLD, DEEP, 2),
                                         (91, (14, 38, 53, 255), (7, 20, 29, 255), 2)]:
        polygon(im, [(128 + math.cos(math.radians(-90 + i * 45)) * radius,
                      128 + math.sin(math.radians(-90 + i * 45)) * radius) for i in range(8)], fill, outline, width)
    d = ImageDraw.Draw(im)
    d.ellipse((sw(48), sw(48), sw(208), sw(208)), outline=(79, 132, 143, 190), width=sw(1))
    d.ellipse((sw(53), sw(53), sw(203), sw(203)), outline=(217, 159, 67, 220), width=sw(1))
    for angle in range(0, 360, 15):
        q = math.radians(angle - 90)
        r1, r2 = (76, 84) if angle % 45 == 0 else (78, 81)
        line(im, [(128 + math.cos(q) * r1, 128 + math.sin(q) * r1),
                  (128 + math.cos(q) * r2, 128 + math.sin(q) * r2)], GOLD if angle % 45 == 0 else (114, 192, 197, 220), 1)
    for angle in (-135, -45, 45, 135):
        x, y = 128 + math.cos(math.radians(angle)) * 95, 128 + math.sin(math.radians(angle)) * 95
        ellipse(im, (x - 3, y - 3, x + 3, y + 3), INK, GOLD, 1)
    line(im, [(91, 32), (128, 22), (165, 32)], (255, 255, 238, 230), 1.4)
    return im


def paint_typhoon(im):
    teal = (53, 222, 190)
    glow(im, (54, 73, 202, 187), teal, 17, 135)
    # Paired cyclone suction rings and swirling vanes.
    for cx, cy, direction in [(80, 128, 1), (176, 128, -1)]:
        for r, col, width in [(37, GOLD, 3), (31, teal, 3), (24, (49, 159, 154, 230), 1.5)]:
            arc(im, cx, cy, r, 32 if direction > 0 else 207, 322 if direction > 0 else 497, col, width)
        for a in range(0, 360, 60):
            q = math.radians(a)
            x, y = cx + math.cos(q) * 30, cy + math.sin(q) * 30
            polygon(im, [(x, y), (x + math.cos(q + .8) * 12, y + math.sin(q + .8) * 12),
                         (x + math.cos(q + 1.1) * 3, y + math.sin(q + 1.1) * 3)], MID, GOLD, 1)
    # Deco sweeper drone body, emerald enamel panels and brass bevels.
    polygon(im, [(76, 117), (91, 102), (165, 102), (180, 117), (170, 145), (148, 156),
                 (108, 156), (86, 145)], (13, 41, 43, 255), GOLD, 2.5)
    polygon(im, [(91, 117), (105, 108), (151, 108), (165, 117), (155, 137), (101, 137)], (23, 120, 87, 255), MID, 1.5)
    polygon(im, [(108, 116), (128, 108), (148, 116), (143, 132), (113, 132)], (116, 246, 192, 255), GOLD, 1)
    line(im, [(128, 110), (128, 132)], (234, 255, 225, 255), 1)
    # Armature, twin suction mouths, and underside sweep brush.
    for x in (80, 176):
        line(im, [(128, 121), (x, 121)], MID, 3)
        ellipse(im, (x - 8, 120, x + 8, 136), (17, 35, 39, 255), GOLD, 1.5)
        ellipse(im, (x - 4, 124, x + 4, 132), teal, (235, 255, 224, 255), 1)
    polygon(im, [(111, 154), (145, 154), (138, 164), (118, 164)], (72, 46, 29, 255), GOLD, 1)
    for x in range(116, 141, 4):
        line(im, [(x, 163), (x - 2, 170)], MID, 1)
    for x, y in [(67, 93), (189, 93), (72, 167), (184, 167)]:
        polygon(im, star(x, y, 5, 2, 4), GOLD, teal, 1)


def paint_prism(im):
    glow(im, (75, 70, 181, 184), (86, 113, 255), 18, 125)
    # Small linked crystal nodes and a sharp ricocheting laser path.
    nodes = [(68, 105), (92, 83), (128, 66), (162, 89), (188, 111), (165, 151), (128, 177), (91, 151)]
    chain = [(61, 142), (78, 111), (96, 128), (115, 95), (129, 118), (148, 81), (160, 117),
             (181, 99), (169, 131), (194, 144)]
    for col, width in [((92, 138, 255, 80), 8), (CYAN, 3.2), (MAGENTA, 1.2)]:
        line(im, chain, col, width)
    for x, y in nodes:
        glow(im, (x - 5, y - 5, x + 5, y + 5), (130, 238, 255), 5, 150)
        polygon(im, [(x, y - 7), (x + 5, y), (x, y + 7), (x - 5, y)], (45, 103, 151, 255), GOLD, 1)
        ellipse(im, (x - 1.5, y - 1.5, x + 1.5, y + 1.5), (248, 255, 255, 255))
    # Central cut diamond with luminous facet planes.
    polygon(im, [(128, 63), (160, 94), (150, 143), (128, 165), (106, 143), (96, 94)],
            (18, 49, 77, 245), GOLD, 2.5)
    polygon(im, [(128, 68), (153, 96), (128, 110), (103, 96)], (102, 224, 255, 245), (231, 255, 255, 255), 1)
    polygon(im, [(103, 96), (128, 110), (128, 158), (110, 139)], (39, 151, 206, 245), CYAN, 1)
    polygon(im, [(153, 96), (128, 110), (128, 158), (146, 139)], (156, 65, 192, 245), MAGENTA, 1)
    polygon(im, [(128, 68), (128, 110), (103, 96)], (206, 255, 255, 245), GOLD, 1)
    polygon(im, [(128, 68), (153, 96), (128, 110)], (113, 197, 255, 245), GOLD, 1)
    line(im, [(128, 74), (128, 155)], (255, 255, 255, 225), 1)
    for x, y, col in [(73, 130, CYAN), (184, 126, MAGENTA), (130, 57, GOLD)]:
        polygon(im, star(x, y, 8, 2.5, 4), (255, 255, 255, 245), col, 1)


def paint_express(im):
    glow(im, (67, 59, 190, 190), (255, 175, 67), 19, 170)
    # Radiant Deco gateway behind the locomotive.
    for r, col, width in [(67, GOLD, 3), (59, MID, 2), (51, (255, 197, 88, 230), 1)]:
        arc(im, 128, 124, r, 190, 350, col, width)
    for x in (61, 195):
        polygon(im, [(x, 151), (x + (8 if x < 128 else -8), 112), (x + (5 if x < 128 else -5), 89),
                     (x + (15 if x < 128 else -15), 111), (x + (19 if x < 128 else -19), 151)],
                (112, 67, 31, 255), GOLD, 1.5)
    for a in range(205, 341, 15):
        q = math.radians(a)
        line(im, [(128 + math.cos(q) * 48, 124 + math.sin(q) * 48),
                  (128 + math.cos(q) * 58, 124 + math.sin(q) * 58)], GOLD, 1)
    # Perspective rails and twin blazing sparks.
    line(im, [(98, 151), (76, 183)], MID, 3)
    line(im, [(139, 150), (164, 183)], MID, 3)
    line(im, [(105, 155), (97, 183)], GOLD, 1.5)
    line(im, [(134, 154), (145, 183)], GOLD, 1.5)
    for x in (86, 170):
        glow(im, (x - 8, 148, x + 8, 164), (255, 178, 53), 7, 210)
        polygon(im, star(x, 155, 12, 3, 4), (255, 241, 173, 255), GOLD, 1)
    # Front three-quarter bullet train: boiler, beveled nose, cab and deco trim.
    polygon(im, [(77, 130), (96, 113), (124, 102), (157, 107), (177, 123), (168, 147),
                 (150, 158), (104, 153), (84, 145)], (39, 43, 47, 255), GOLD, 2.5)
    polygon(im, [(81, 130), (106, 117), (137, 113), (164, 125), (154, 144), (105, 143)],
            (173, 113, 43, 255), (255, 223, 151, 255), 1.5)
    polygon(im, [(81, 130), (106, 117), (120, 131), (106, 147), (86, 143)],
            (255, 204, 95, 255), GOLD, 1)
    polygon(im, [(111, 114), (119, 96), (143, 91), (157, 107), (138, 116)],
            (22, 31, 42, 255), GOLD, 2)
    polygon(im, [(121, 111), (125, 101), (141, 98), (150, 108), (138, 112)],
            (70, 204, 220, 255), (239, 255, 226, 255), 1)
    line(im, [(84, 135), (105, 140), (151, 139), (163, 129)], (255, 240, 191, 255), 2)
    ellipse(im, (91, 146, 105, 160), (15, 21, 27, 255), GOLD, 2)
    ellipse(im, (145, 147, 159, 161), (15, 21, 27, 255), GOLD, 2)
    ellipse(im, (96, 150, 100, 154), GOLD)
    ellipse(im, (150, 151, 154, 155), GOLD)
    for x, y in [(71, 115), (182, 126), (128, 78)]:
        polygon(im, star(x, y, 5, 1.7, 4), GOLD, (255, 171, 55, 255), 1)


def save_icons():
    out = ROOT / "assets/art/skills"
    out.mkdir(parents=True, exist_ok=True)
    for name, painter, accent in [
        ("skill_typhoon_drones", paint_typhoon, (38, 224, 164)),
        ("skill_prism_ricochet", paint_prism, (86, 139, 255)),
        ("skill_phantom_express", paint_express, (255, 175, 60)),
    ]:
        im = medallion(accent)
        painter(im)
        im.resize((SIZE, SIZE), Image.Resampling.LANCZOS).save(out / f"{name}.png", optimize=True)


def tier_prompt(skill, tier):
    if skill == "typhoon_drones":
        count = [2, 3, 4, 6, 8, 12][tier - 1]
        return (f"{count} emerald suction drones: crisp brass deployment chime, layered mechanical turbine ignition, "
                "electric whizzing drones swirl rapidly through stereo space with suction-ring airflow. "
                f"Tier {tier} of 6 escalation: build a jet turbine armada hum, harmonic suction chorus and deep "
                "distorted seismic sub bass drop, then leave a short shimmering metallic tail. Punchy anime game sound effect.")
    if skill == "prism_ricochet":
        hits = [3, 5, 7, 9, 11, 14][tier - 1]
        return (f"Crisp faceted crystal prism charging with a bright glassy rising tone, then exactly around {hits} "
                "rapid bouncing laser ricochet snaps, each distinct cyan magenta gold energy zip rebounds between "
                f"crystal nodes. Tier {tier} of 6 escalation. Finish with a bass boosted crystalline shatter detonation, "
                "bright tinkling fragments and tight sub impact. High budget anime game sound effect.")
    return ("Dimensional portal snap opens, followed immediately by an iconic enormous brass locomotive horn "
            "BWWAAAMMM, then a spectral bullet train turbine roars past on steel rails with doppler rush, twin rail "
            "sparks and explosive steam plasma shockwave slam. "
            f"Tier {tier} of 6 escalation: make the horn, low end, passing train and final impact progressively "
            "larger, denser and more powerful. Premium anime game sound effect.")


DURATIONS = {
    "typhoon_drones": [2.0, 2.25, 2.5, 2.8, 3.1, 3.4],
    "prism_ricochet": [1.7, 1.95, 2.2, 2.45, 2.75, 3.0],
    "phantom_express": [2.0, 2.25, 2.5, 2.75, 3.0, 3.3],
}


def api_key():
    env_path = Path.home().joinpath(".t3/scratch/2026-11-20-i-want-to-create-a-21ee8d00/.env.local")
    env = env_path.read_text(encoding="utf-8")
    match = re.search(r"^\s*(?:export\s+)?ELEVENLABS_API_KEY\s*=\s*(.*?)\s*$", env, re.M)
    if not match:
        raise RuntimeError("ELEVENLABS_API_KEY missing from configured env file")
    return match.group(1).strip().strip("\"'")


def generate(key, prompt, duration):
    body = json.dumps({"text": prompt, "duration_seconds": duration, "prompt_influence": 0.55}).encode()
    req = request.Request("https://api.elevenlabs.io/v1/sound-generation", data=body,
                          headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"},
                          method="POST")
    try:
        with request.urlopen(req, timeout=150) as response:
            return response.read()
    except error.HTTPError as exc:
        raise RuntimeError(f"ElevenLabs generation failed (HTTP {exc.code}): {exc.read(400).decode(errors='replace')}") from None


def decode_mp3(blob):
    proc = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-f", "f32le", "-ac", "1",
                           "-ar", str(RATE), "pipe:1"], input=blob, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, check=True)
    return np.frombuffer(proc.stdout, dtype="<f4").astype(np.float64)


def master(raw, duration, tier):
    n = round(duration * RATE)
    x = raw[:n].copy()
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    # Trim silence and move useful onset under the 15 ms limit.
    hits = np.flatnonzero(np.abs(x) > 10 ** (-45 / 20))
    if len(hits) and hits[0] > 0:
        x = np.pad(x[hits[0]:], (0, max(0, n - (len(x) - hits[0]))))[:n]
    t = np.arange(n) / RATE
    impact = duration * (0.43 if tier < 3 else 0.49)
    if tier >= 3:
        a, b = max(0, int((impact - .05) * RATE)), min(n, int(impact * RATE))
        x[a:b] *= np.linspace(1, .12, max(1, b - a))
    rel = t - impact
    sweep_len = duration * .56
    phase = 2 * np.pi * (58 * rel + (32 - 58) * rel ** 2 / (2 * sweep_len))
    env = np.where(rel >= 0, np.exp(-np.maximum(rel, 0) / (duration * (.24 if tier < 4 else .34))), 0)
    amp = [.12, .21, .31, .44, .58, .65][tier - 1]
    kick = (np.sin(phase) + .22 * np.sin(2 * phase + .17)) * env * amp
    x += kick if tier >= 2 else kick * .55
    # Consistent metallic attack and phase locked, progressively stronger sub punch.
    bell = np.zeros(n)
    start = int(duration * .12 * RATE)
    length = min(n - start, int(.22 * RATE))
    tt = np.arange(length) / RATE
    bell[start:start + length] = (.07 + .025 * tier) * np.exp(-tt * (16 - 1.5 * min(tier, 6))) * (
        np.sin(2 * np.pi * 1320 * tt) + .45 * np.sin(2 * np.pi * 1980 * tt + .3))
    x += bell
    drive = 1 + amp * 3.5
    x = np.tanh(x * drive) / np.tanh(drive)
    peak = np.max(np.abs(x)) + 1e-12
    x *= min(1, 10 ** (-1 / 20) / peak)
    return x.astype(np.float32)


def write_wav(path, samples):
    pcm = np.clip(np.round(samples * 32767), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(pcm.tobytes())


def create_audio():
    key = api_key()
    out = ROOT / "assets/audio/skills"
    out.mkdir(parents=True, exist_ok=True)
    paths = {}
    for skill in DURATIONS:
        paths[skill] = []
        for tier, duration in enumerate(DURATIONS[skill], 1):
            print(f"Generating {skill} tier {tier} ({duration:.2f}s)")
            raw = decode_mp3(generate(key, tier_prompt(skill, tier), duration))
            samples = master(raw, duration, tier)
            path = out / f"{skill}_t{tier}.wav"
            write_wav(path, samples)
            paths[skill].append(path)
    return paths


def create_showcase(paths):
    segments = []
    silence = np.zeros(round(.55 * RATE), dtype=np.float32)
    for skill in paths:
        for index in (0, 5):
            with wave.open(str(paths[skill][index]), "rb") as source:
                samples = np.frombuffer(source.readframes(source.getnframes()), dtype="<i2").astype(np.float32) / 32768
            segments.extend((samples, silence))
    mono = np.concatenate(segments)
    stereo = np.column_stack((mono, mono))
    pcm = np.clip(stereo * 32767, -32768, 32767).astype("<i2")
    destination = ROOT / "evidence/sfx-elevenlabs-v2/showcase_wave13_creative_skills.mp3"
    destination.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(RATE), "-ac", "2",
                    "-i", "pipe:0", "-b:a", "192k", str(destination)], input=pcm.tobytes(), check=True)


def main():
    save_icons()
    paths = create_audio()
    create_showcase(paths)
    print("Created 3 icons, 18 mastered WAVs, and the Wave 13 showcase MP3.")


if __name__ == "__main__":
    main()
