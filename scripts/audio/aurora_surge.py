"""Rebuild Aurora's two-note ice whistle with the Python standard library."""
import math
from pathlib import Path
import random
import struct
import wave

RATE = 32000
LENGTH = .475
PATH = Path(__file__).resolve().parents[2] / "assets/audio/aurora/surge.wav"


def note(t, pitch, lift, decay):
    if t < 0:
        return 0
    # A small upward flick settles into a clear whistle above the motor.
    phase = math.tau * (pitch*t - lift*.008*(1-math.exp(-t/.008)))
    ice = math.sin(phase) + .19*math.sin(2.003*phase)
    ice += .24*math.sin(3.28*phase)*math.exp(-t/.025)
    return ice * (1-math.exp(-t/.004))*math.exp(-t/decay)


def render():
    rng = random.Random(524)
    stereo = []
    prev = 0
    for i in range(round(LENGTH*RATE)):
        t = i/RATE
        a = note(t, 880, 320, .087)
        d = note(t-.143, 1174.659, 245, .111)
        n = rng.uniform(-1, 1)
        frost = .055*(n-prev)*math.exp(-((t-.113)/.052)**2)
        prev = n
        fade = min(1, t/.002, (LENGTH-t)/.085)
        stereo.extend(((a+.73*d+frost)*fade, (.73*a+d+frost)*fade))
    scale = .46*32767/max(map(abs, stereo))
    return struct.pack(f"<{len(stereo)}h", *(round(v*scale) for v in stereo))


if __name__ == "__main__":
    PATH.parent.mkdir(parents=True,exist_ok=True)
    with wave.open(str(PATH),"wb") as wav:
        wav.setparams((2,2,RATE,0,"NONE",""))
        wav.writeframes(render())
