"""Three quiet sounds made from noise and sines. No outside recordings.

encore/carriage.wav   inside the moving train: muffled wheels, rail joints, wood
boss/storm.wav        wind round the ruined arena, the bed under the last fight
orbital/weight.wav    the low end of the floor clock's strike

The loops are shaped as one long spectrum, so the end meets the start.
"""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parents[2] / "assets/audio"
rng = np.random.default_rng(12)


def noise(n, low, high, tilt):
    f = np.maximum(np.fft.rfftfreq(n, 1 / RATE), 1.0)
    shape = (f / low) ** tilt / np.sqrt(1 + (low / f) ** 6) / np.sqrt(1 + (f / high) ** 6)
    x = np.fft.irfft(shape * np.exp(1j * rng.uniform(0, 2 * np.pi, len(f))), n)
    return x / np.sqrt(np.mean(x * x))


def swell(n, turns, floor):
    t = np.arange(n) / n * 2 * np.pi
    s = sum(np.sin(k * t + rng.uniform(0, 2 * np.pi)) / (i + 1) for i, k in enumerate(turns))
    s = (s - s.min()) / (s.max() - s.min())
    return floor + (1 - floor) * s


def drop(track, at, sound):
    """Lay a sound down at a time; its tail runs over the seam."""
    where = (int(at * RATE) + np.arange(len(sound))) % len(track)
    np.add.at(track, where, sound)


def thump(seconds, pitch, fall, grit):
    t = np.arange(int(seconds * RATE)) / RATE
    body = np.sin(2 * np.pi * pitch * t) * np.exp(-t / fall)
    edge = noise(len(t), 260, 900, -0.4) * np.exp(-t / 0.016) * grit
    return (body + edge) * np.minimum(1.0, t / 0.003)


def save(name, x, rms):
    x = x * rms / np.sqrt(np.mean(x * x))
    if np.abs(x).max() > 0.85:
        sys.exit("%s peaks at %.2f" % (name, np.abs(x).max()))
    with wave.open(str(OUT / name), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes((x * 32767).astype("<i2").tobytes())
    print("%-22s %.1f s  peak %.2f" % (name, len(x) / RATE, np.abs(x).max()))


# Two bogies cross each joint: da-dum, da-dum, then open rail.
n = RATE * 12
coach = noise(n, 45, 190, -0.8) * swell(n, [3, 5], 0.8) + noise(n, 300, 800, -1.0) * 0.16
joints = np.zeros(n)
for k in range(8):
    for step, loud in ((0.0, 1.0), (0.15, 0.8), (0.56, 0.9), (0.71, 0.7)):
        drop(joints, k * 1.5 + step, thump(0.3, rng.uniform(78, 92), 0.05, 0.22) * loud * rng.uniform(0.85, 1.1))
for at in (2.9, 7.3, 10.4):
    m = int(0.5 * RATE)
    creak = noise(m, 420, 640, 0) * np.hanning(m) * (0.5 + 0.5 * np.sin(2 * np.pi * 23 * np.arange(m) / RATE))
    drop(joints, at, creak * 0.10)
save("encore/carriage.wav", coach * 0.30 + joints * 1.5, 0.028)

n = RATE * 20
gust = swell(n, [2, 3, 7], 0.35)
storm = noise(n, 70, 420, -0.7) * gust + noise(n, 480, 700, 0) * 0.16 * swell(n, [3, 4, 9], 0.0) ** 2.5
storm += noise(n, 1500, 3800, -0.4) * 0.08 * gust ** 2
save("boss/storm.wav", storm, 0.045)

t = np.arange(int(1.9 * RATE)) / RATE
weight = np.sin(2 * np.pi * (52 * t + 1.6 * (1 - np.exp(-t / 0.05)))) * np.exp(-t / 0.55)
weight += 0.35 * np.sin(2 * np.pi * 104 * t) * np.exp(-t / 0.28)
save("orbital/weight.wav", weight * np.minimum(1.0, t / 0.006) * np.minimum(1.0, (1.9 - t) / 0.2), 0.16)
