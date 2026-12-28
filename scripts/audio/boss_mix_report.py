"""Levels of the Proprietor's warnings against what covers them.

    python scripts/audio/boss_mix_report.py DIR [DIR ...]     one column per recording

DIR holds what verify/focused/boss_mix.gd recorded. dB, RMS unless it says peak.
"""
import json
import sys
from pathlib import Path
import numpy as np
from scipy.io import wavfile


def load(folder, name):
    rate, data = wavfile.read(Path(folder) / f"{name}.wav")
    return rate, data.astype(np.float64).reshape(len(data), -1).mean(1) / 32768.0


def rms(x):
    return 20 * np.log10(max(1e-5, np.sqrt(np.mean(x * x)))) if len(x) else -100.0


def cut(pair, start, long):
    rate, x = pair
    return x[max(0, int(start * rate)):int((start + long) * rate)]


def onset(pair, after=0.0, floor=0.004):
    rate, x = pair
    at = int(after * rate)
    hot = np.nonzero(np.abs(x[at:]) > floor)[0]
    return (at + hot[0]) / rate if len(hot) else after


def clearest(warn, rest, at, long):
    """How far the warning stands out in its best octave: what the ear picks out."""
    rate = warn[0]
    a, b = cut(warn, at, long), cut(rest, at, long)
    n = min(len(a), len(b))
    power = [np.abs(np.fft.rfft(x[:n] * np.hanning(n))) ** 2 for x in (a, b)]
    hz = np.fft.rfftfreq(n, 1 / rate)
    best = (-99.0, 0)
    for low in (125, 250, 500, 1000, 2000, 4000, 8000):
        band = (hz >= low) & (hz < low * 2)
        best = max(best, (10 * np.log10((power[0][band].sum() + 1e-9) / (power[1][band].sum() + 1e-9)), low))
    return best[0]


def measure(folder):
    out = {}
    warn = load(folder, "claw_warn")
    at = onset(warn)
    out["claw alone, first 250 ms"] = rms(cut(warn, at, .25))
    out["claw alone, peak"] = 20 * np.log10(np.abs(warn[1]).max())
    warn, rest = load(folder, "claw_struck_warn"), load(folder, "claw_struck_rest")
    at = onset(warn)
    out["claw over Nick's hit, 250 ms"] = rms(cut(warn, at, .25)) - rms(cut(rest, at, .25))
    out["claw in its clearest octave"] = clearest(warn, rest, at, .25)
    warn, rest = load(folder, "ring_warn"), load(folder, "ring_rest")
    # The wind-up comes first. The ring is what follows a long silence.
    rate, x = warn
    hot = np.nonzero(np.abs(x) > 0.004)[0]
    at = hot[np.argmax(np.diff(hot)) + 1] / rate
    out["ring edge, first 150 ms"] = rms(cut(warn, at, .15))
    out["ring after its edge, 150-450 ms"] = rms(cut(warn, at + .15, .3))
    out["slam tail under the ring edge"] = rms(cut(rest, at, .15))
    out["ring edge over slam tail"] = out["ring edge, first 150 ms"] - out["slam tail under the ring edge"]
    warn, rest = load(folder, "gunfire_warn"), load(folder, "gunfire_rest")
    at = onset(warn)
    out["held fire before the warning"] = rms(cut(rest, at - .6, .6))
    out["held fire, 180 ms from the warning"] = rms(cut(rest, at + .02, .18))
    out["held fire, 400 ms later"] = rms(cut(rest, at + .5, .4))
    out["thrust warning over held fire"] = rms(cut(warn, at, .2)) - rms(cut(rest, at, .2))
    out["thrust warning in its clearest octave"] = clearest(warn, rest, at, .2)
    out["held-fire warning, peak"] = 20 * np.log10(np.abs(warn[1]).max())
    chime = Path(folder) / "last_chime.json"
    if chime.exists():
        notes = json.loads(chime.read_text(encoding="utf-8"))
        warn, rest = load(folder, "last_chime_warn"), load(folder, "last_chime_rest")
        at = onset(warn)
        for key in ("chime_high", "chime_low"):
            start = at + notes[key] - notes["chime_high"]
            out[f"{key} over gunfire, 200 ms"] = rms(cut(warn, start, .2)) - rms(cut(rest, start, .2))
    if (Path(folder) / "reload_warn.wav").exists():
        warn, rest = load(folder, "reload_warn"), load(folder, "reload_rest")
        at = onset(warn)
        out["reload under the warning, 180 ms"] = rms(cut(rest, at + .02, .18))
        out["thrust warning over the reload"] = rms(cut(warn, at, .2)) - rms(cut(rest, at, .2))
        out["same, in its clearest octave"] = clearest(warn, rest, at, .2)
    rate, x = load(folder, "dry_rest")
    # Two shots 0.2 s apart use up the paper; the click follows the second one.
    # It is a bright sound: listen where the shots' boom is not.
    tone = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / rate)
    tone[(hz < 1500) | (hz > 9000)] = 0
    bright = np.fft.irfft(tone, len(x))
    shot = onset((rate, bright), floor=0.05)
    steps = [rms(cut((rate, bright), shot + .40 + i * .02, .02)) for i in range(15)]
    at = int(np.argmax(steps))
    out["dry click over the 60 ms before it"] = steps[at] - rms(cut((rate, bright), shot + .33 + at * .02, .06))
    return out


if __name__ == "__main__":
    columns = [measure(folder) for folder in sys.argv[1:]]
    for key in dict.fromkeys(k for c in columns for k in c):
        print(f"{key:38}" + "".join(f"{c[key]:9.1f}" if key in c else "        -" for c in columns))
