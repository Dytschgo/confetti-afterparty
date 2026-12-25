"""Original brass discovery sequence. Rebuild with Python, NumPy and SciPy."""
import hashlib
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt


OUT = Path(__file__).resolve().parents[2] / "assets/audio/forge"
RATE = 32000
FS = RATE * 2
D4 = 293.664768
# File, length, peak dBFS and strokes (onset, semitones above D4, strength).
SCORES = {
    "plate_1": (.68, -12, [(0, 0, 1), (.075, 12, .40)]),
    "plate_2": (.84, -11, [(0, 7, 1), (.075, 12, .46), (.154, 19, .37)]),
    "gold_key": (1.55, -9, [(0, -12, 1.25), (.083, 7, .55), (.156, 12, .74),
                            (.228, 16, .47), (.300, 19, .51), (.400, 24, .52)]),
}


def render(name):
    duration, peak, notes = SCORES[name]
    final = name == "gold_key"
    t = np.arange(round(duration * FS)) / FS
    rng = np.random.default_rng(7060 + len(notes))

    def air(low, high):
        b = butter(2, (low, high), fs=FS, output="sos", btype="bandpass")
        z = sosfilt(b, rng.normal(size=len(t)))
        return z / z.std()

    def attack(x, rise):
        return 1 - np.exp(-x / rise)

    # High, irregular modes decay first. The tuned octave sustains below them.
    stereo = np.zeros((len(t), 2))
    for i, (offset, interval, strength) in enumerate(notes):
        u = np.maximum(0, t - offset)
        f = D4 * 2 ** (interval / 12)
        phase = 2 * np.pi * f * (u + .00022 * attack(u, .011))
        bell = np.zeros_like(u)
        for ratio, level, decay in ((1, .69, 6), (1.006, .23, 7), (2.01, .41, 9),
                                    (2.73, .31, 18), (4.17, .26, 29), (6.39, .19, 42)):
            bell += level * np.sin(ratio * phase) * np.exp(-u * decay * (.68 if final else 1))
        bell += air(1800, 8700) * np.exp(-u * 154) * (.32 if i == 0 else .14)
        bell *= attack(u, .00055) * strength
        stereo[:, i % 2] += bell
        stereo[:, 1 - i % 2] += bell * (.77 if i else 1)

    # Hammer bed and the rush of metal filling the mould, followed by a hiss.
    base = D4 * (.25 if final else .5)
    hammer = 2 * np.pi * (base * t + 2.9 * attack(t, .013))
    body = np.sin(hammer) + .32 * np.sin(hammer * 2)
    body *= attack(t, .002) * np.exp(-t * (9 if final else 23))
    stereo += body[:, None] * (.87 if final else .46)
    for side in range(2):
        if final:
            swirl = .80 + .20 * np.sin(2 * np.pi * (5 * t + 2 * t*t) + side)
            stereo[:, side] += .31 * air(120, 610) * attack(t, .079) * np.exp(-3*t) * swirl
        steam = air(1400, 6600) * attack(t, .047) * np.exp(-t * (3.8 if final else 10))
        stereo[:, side] += steam * (.115 if final else .067)
        # Unequal reflections keep the first stroke in the centre.
        dry = stereo[:, side].copy()
        for seconds, gain in ((.021, .15), (.048, -.095), (.097, .074)):
            n = round((seconds + side * .006) * FS)
            stereo[n:, side] += gain * dry[:-n]

    stereo = np.tanh(stereo * 1.13)
    stereo *= np.clip((duration - t) / .116, 0, 1)[:, None]
    y = resample_poly(stereo, 1, FS // RATE, axis=0)
    y *= 10 ** (peak / 20) / np.max(np.abs(y))
    y[[0, -1]] = 0
    return np.rint(32767 * y).astype("<i2")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for cue in SCORES:
        samples = render(cue)
        path = OUT / (cue + ".wav")
        with wave.open(str(path), "wb") as wav:
            wav.setparams((2, 2, RATE, len(samples), "NONE", ""))
            wav.writeframes(samples.tobytes())
        print(cue, hashlib.sha256(path.read_bytes()).hexdigest())
