"""Original Night Piston lock and return. Rebuild with Python 3, no samples."""

import math
from pathlib import Path
import random
import struct
import wave


RATE = 32000
LENGTH = 0.240
PATH = Path(__file__).resolve().parents[2] / "assets/audio/void/piston_strike.wav"


def bend(t, note, fall, decay):
    return math.tau * (note*t + fall*decay*(1-math.exp(-t/decay)))


def render():
    rng = random.Random(8017)
    out = []
    previous = 0.0
    for i in range(round(RATE * LENGTH)):
        t = i / RATE
        noise = rng.uniform(-1, 1)
        air = noise - previous
        previous = noise
        # Hard valve click, pitched cylinder compression and steel resonance.
        phase = bend(t, 83, 410, 0.009)
        body = math.sin(phase) + 0.45*math.sin(2*phase + 0.7*math.sin(phase))
        lock = body*math.exp(-t/0.050) + 0.59*air*math.exp(-t/0.006)
        lock += 0.50*math.sin(math.tau*1250*t)*math.exp(-t/0.037)
        lock += 0.26*math.sin(math.tau*3137*t)*math.exp(-t/0.016)
        # The ratchet answers a fifth above the lock, then vents pressure.
        r = max(0.0, t - 0.074)
        snap = 0.47*math.sin(math.tau*1875*r)*math.exp(-r/0.035)
        snap += 0.59*math.sin(bend(r, 162, 660, 0.005))*math.exp(-r/0.025)
        snap += 0.21*air*math.exp(-r/0.026)
        signal = math.tanh(1.50*(lock + min(1, r/0.001)*snap))
        out.append(signal * min(1, t/0.0006, (LENGTH-t)/0.055))
    scale = 0.50 * 32767 / max(map(abs, out))
    return struct.pack(f"<{len(out)}h", *(round(sample*scale) for sample in out))


if __name__ == "__main__":
    PATH.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(PATH), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", ""))
        wav.writeframes(render())
