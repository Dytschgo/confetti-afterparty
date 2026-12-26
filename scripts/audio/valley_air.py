"""Open air over the Confetti Works: a breeze through the woods and water far off.

Writes assets/audio/valley/air.wav. The noise is shaped as one long spectrum, so
the end meets the start and the loop has no seam. No outside recordings.
"""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 44100
SECONDS = 24
N = RATE * SECONDS
OUT = Path(__file__).resolve().parents[2] / "assets/audio/valley/air.wav"
rng = np.random.default_rng(100)
freqs = np.fft.rfftfreq(N, 1 / RATE)


def noise(shape):
    phase = np.exp(1j * rng.uniform(0, 2 * np.pi, len(freqs)))
    x = np.fft.irfft(shape * phase, N)
    return x / np.sqrt(np.mean(x * x))


def band(low, high, tilt):
    f = np.maximum(freqs, 1.0)
    return (f / low) ** tilt / np.sqrt(1 + (low / f) ** 6) / np.sqrt(1 + (f / high) ** 6)


def swell(turns, floor):
    """Slow gusts. Whole turns only, so they also meet at the seam."""
    t = np.arange(N) / N * 2 * np.pi
    s = sum(np.sin(k * t + rng.uniform(0, 2 * np.pi)) / (i + 1) for i, k in enumerate(turns))
    s = (s - s.min()) / (s.max() - s.min())
    return floor + (1 - floor) * s ** 1.6


gust = swell([2, 3, 7], 0.30)
breeze = noise(band(110, 520, -0.9)) * gust
leaves = noise(band(1900, 5200, -0.5)) * gust ** 1.7 * swell([5, 11, 17], 0.35)
water = noise(band(320, 2100, -0.75)) * swell([1, 4], 0.85)
mix = breeze * 1.0 + leaves * 0.20 + water * 0.24
mix *= 0.023 / np.sqrt(np.mean(mix * mix))
peak = np.abs(mix).max()
if peak > 0.8:
    sys.exit("peak %.2f" % peak)
with wave.open(str(OUT), "wb") as out:
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(RATE)
    out.writeframes((mix * 32767).astype("<i2").tobytes())
print("%s  %.1f s  peak %.2f  seam %.4f" % (OUT.name, SECONDS, peak, abs(mix[0] - mix[-1])))
