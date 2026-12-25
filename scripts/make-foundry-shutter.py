"""Render the original foundry roll-up cue. Python 3, NumPy and SciPy."""
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 32000
DURATION = 1.05  # FoundryBays.LIFT_SECONDS
OUT = Path(__file__).resolve().parents[1] / "assets/audio/forge/shutter.wav"


def render():
    rng = np.random.default_rng(8831)
    t = np.arange(round(RATE * DURATION)) / RATE
    u = t / DURATION
    speed = 4 * u * (1 - u)
    travel = u * u * (3 - 2 * u)

    def grain(lo, hi):
        bp = butter(2, [lo, hi], btype="bandpass", fs=RATE, output="sos")
        noise = sosfilt(bp, rng.standard_normal(len(t)))
        return noise / noise.std()

    # Chain carriage and sliding rail. Leave the brass melody's mids open.
    drum = np.cumsum(2 * np.pi / RATE * (63 + 52 * speed))
    rail = speed * (0.057 * np.sin(drum) + 0.033 * grain(95, 320))
    rail += speed**2 * 0.013 * grain(3300, 5400)
    mix = np.column_stack((rail, rail))
    strike = grain(1800, 6100)

    def click(at, hz, strength, decay, pan):
        age = np.maximum(0, t - at)
        phase = 2 * np.pi * hz * age
        metal = np.sin(phase) + 0.39 * np.sin(phase * 2.74)
        snap = 0.52 * strike * np.exp(-age / 0.0028)
        hit = (metal * np.exp(-age / decay) + snap) * (1 - np.exp(-age * 2400))
        mix[:] += (strength * hit[:, None]) * [1 - pan, 1 + pan]

    click(0.008, 156, 0.21, 0.026, 0.08)
    # Fixed tooth spacing in metres, following the shutter's eased motion.
    for i in range(16):
        at = np.interp((i + 0.48) / 16, travel, t)
        click(at, 214 + 7 * i, 0.067 + 0.004 * i, 0.013, (-1)**i * 0.15)
        click(at + 0.009, 144, 0.048, 0.009, 0.0)
    click(0.960, 314, 0.24, 0.017, -0.20)
    click(0.977, 103, 0.49, 0.026, 0.04)
    mix *= np.clip((DURATION - t) / 0.018, 0, 1)[:, None] ** 2
    mix *= 10 ** (-13 / 20) / np.max(np.abs(mix))
    return np.rint(32767 * mix).astype("<i2")


if __name__ == "__main__":
    samples = render()
    with wave.open(str(OUT), "wb") as dest:
        dest.setparams((2, 2, RATE, len(samples), "NONE", "not compressed"))
        dest.writeframes(samples.tobytes())
