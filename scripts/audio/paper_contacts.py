"""Original dry, wet, frozen and charged paper foley. No source recordings.

Run with Python 3 and reimport the project to refresh the short World cues.
"""
import array
import math
from pathlib import Path
import random
import sys
import wave


DEST = Path(__file__).resolve().parents[2] / "assets/audio/foley"
RATE = 32000


def render(name, duration, seed):
    rng = random.Random(seed)
    out = [0.0] * round(duration * RATE)

    def air(start, length, low, high, gain, attack=0.10):
        """A noisy scraping transient through two one-pole filters."""
        begin = round(start * RATE)
        size = round(length * RATE)
        a = 1.0 - math.exp(-math.tau * low / RATE)
        b = 1.0 - math.exp(-math.tau * high / RATE)
        lo = hi = 0.0
        for i in range(min(size, len(out) - begin)):
            s = i / size
            x = rng.uniform(-1, 1)
            lo += (x - lo) * a
            hi += (x - hi) * b
            env = min(1, s / attack) * (1 - s) ** 1.6
            out[begin + i] += (hi - lo) * gain * env

    def resonance(start, initial, end, seconds, gain):
        """Damped impact with changing tension, used for drips and shards."""
        begin = round(start * RATE)
        phase = rng.random() * math.tau
        for i in range(min(round(seconds * RATE), len(out) - begin)):
            s = i / (seconds * RATE)
            phase += math.tau * (end + (initial - end) * math.exp(-s * 4)) / RATE
            out[begin + i] += gain * min(1, i / 12) * math.sin(phase) * math.exp(-6 * s)

    if name == "peel":
        # Short, uneven tears followed by the pressure seal breaking.
        air(0.0, 0.23, 220, 2200, 0.85, 0.50)
        for n in range(21):
            s = n / 21
            air(0.105 * math.sqrt(s), 0.015, 740, 7400, 0.13 + 0.33 * s)
        resonance(0.096, 215, 68, 0.15, 0.44)
        for _ in range(13):
            f = rng.uniform(360, 1650)
            resonance(rng.uniform(0.11, 0.29), f, f * 1.88, rng.uniform(0.024, 0.062), 0.125)
        air(0.104, 0.22, 1200, 9500, 0.27)
    elif name == "crack":
        air(0.0, 0.072, 110, 2500, 0.82, 0.04)
        air(0.018, 0.10, 2100, 12500, 0.62, 0.025)
        resonance(0.001, 540, 93, 0.08, 0.45)
        for _ in range(22):
            at = 0.033 + rng.random() ** 2 * 0.19
            f = rng.uniform(1750, 7200)
            resonance(at, f, f * 0.93, rng.uniform(0.03, 0.15), rng.uniform(0.035, 0.11))
            air(at, 0.013, 2300, 11100, 0.20)
    elif name == "arc":
        for start in (0.0, 0.072):
            resonance(start, 1960, 88, 0.115, 0.45)
            air(start, 0.12, 590, 4000, 0.71)
            for _ in range(16):
                air(start + rng.random() ** 2 * 0.064, 0.008, 3100, 11500, 0.30)
    elif name in ("cling", "gold"):
        for _ in range(19):
            at = rng.random() * 0.128
            air(at, rng.uniform(0.011, 0.042), 1550, 10500, 0.27)
            if name == "gold":
                f = rng.uniform(3200, 7900)
                resonance(at, f, f * 1.02, 0.104, 0.052)
        air(0.004, 0.20, 380, 2450, 0.56)
        if name == "cling":
            resonance(0.07, 815, 186, 0.083, 0.28)
    else:
        air(0.0, duration, 180, 1520, 1.2, 0.45)
        air(0.03, duration * 0.80, 660, 3900, 0.43, 0.29)
        if name == "ember":
            for _ in range(15):
                air(rng.uniform(0.016, 0.225), 0.018, 1600, 7300, 0.25)
        elif name == "draft":
            for n in range(5):
                air(n * 0.044, 0.058, 330, 2900, 0.90)
        else:
            resonance(0.035, 310, 780, duration * 0.82, 0.13)

    # Use a common body level with soft peak limiting and quiet ends.
    rms = math.sqrt(sum(v * v for v in out) / len(out))
    scale = 10 ** (-21 / 20) / rms
    samples = array.array("h")
    for i, v in enumerate(out):
        env = min(1, i / 32, (len(out) - i - 1) / 250)
        samples.append(round(23000 * env * math.tanh(v * scale / 0.70)))
    if sys.byteorder != "little":
        samples.byteswap()
    with wave.open(str(DEST / f"paper_{name}.wav"), "wb") as writer:
        writer.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        writer.writeframes(samples.tobytes())


if __name__ == "__main__":
    for i, (key, length) in enumerate([("peel", 0.36), ("crack", 0.38), ("arc", 0.22),
                                        ("cling", 0.22), ("gold", 0.24), ("lift", 0.32),
                                        ("ember", 0.29), ("draft", 0.30)]):
        render(key, length, 4819 + i)
