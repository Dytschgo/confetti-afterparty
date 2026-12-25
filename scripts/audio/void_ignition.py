"""Original Void motor ignition. Run with Python 3, NumPy and SciPy."""
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt

RATE = 32000
OS = 4
DEST = Path(__file__).resolve().parents[2] / "assets/audio/void/ignition.wav"


def render():
    # Oversample the FM and waveshaping, then band-limit before decimation.
    fs = RATE * OS
    t = np.arange(round(0.72 * fs)) / fs
    rng = np.random.default_rng(6197)
    sin, exp = np.sin, np.exp

    def noise(lo, hi):
        filt = butter(2, [lo, hi], btype="bandpass", fs=fs, output="sos")
        n = sosfilt(filt, rng.standard_normal(len(t)))
        return n / n.std()

    def fall(time, floor, depth, decay):
        return 2*np.pi*(floor*time + depth*decay*(1-exp(-time/decay)))

    def ramp(x):
        return np.clip(x, 0, 1)

    # Switch arcs, the intake pinches shut, then a small pocket of silence.
    arc = fall(t, 760, 3740, .002)
    snap = np.tanh(1.5*sin(arc) + .85*noise(1100, 7300))*exp(-t/.005)
    rise = 2*np.pi*(168*t + 17300*t*t)
    suck = np.tanh(sin(rise + 1.4*sin(.7*rise)) + .38*noise(430, 3600))
    start = .85*snap*ramp(t/.0003) + .74*suck*(t/.051)**2*ramp((.054-t)/.003)

    # The motor catches at 64 ms. Keep the pressure drop centred in mono.
    x = np.maximum(0, t-.064)
    hit = ramp(x/.0007)
    piston = fall(x, 44, 231, .026)
    sub = sin(piston) + .47*sin(2*piston + .7*sin(piston))
    slam = (1.9*sub + .53*sin(3*piston))*exp(-x*4.8)
    grit = noise(230, 3400)
    fracture = (1.4*grit + .5*noise(2300, 8300))*exp(-x*44)
    # Fast plasma whip over a slower falling rasp. The second tooth
    # follows the first through the body of the sound, then decays into air.
    whip = fall(x, 122, 2410, .045)
    rip = sin(whip + 1.3*sin(.618*whip))*exp(-x*10)
    tooth = fall(x, 63, 462, .136)
    rasp = sin(tooth + 2.85*sin(1.513*tooth) + .42*sin(4.54*tooth))
    growl = (rasp + .63*sin(3.025*tooth + 1.5*sin(tooth)) + .29*grit)
    growl *= (1-exp(-x*19))*exp(-x*3.95)
    mid = np.tanh(1.25*slam + fracture + .96*rip + 2.35*growl)
    mid = hit*(.76*mid + .24*np.tanh(slam)) + start

    # Diffuse metallic reflections from the intake casing.
    bright = sosfilt(butter(2, 300, btype="highpass", fs=fs, output="sos"), mid*hit)
    stereo = []
    for delays in ((.013, .031, .097), (.018, .043, .084)):
        reflections = sum(a*np.roll(bright, round(d*fs))*(x >= d)
                          for a, d in zip((.22, -.16, .10), delays))
        air = noise(870, 5400)*hit*(1-exp(-x*35))*exp(-x*6)
        stereo.append(np.tanh(1.22*mid + reflections + .18*air))
    y = np.column_stack(stereo)
    y = sosfilt(butter(2, 23, btype="highpass", fs=fs, output="sos"), y, axis=0)
    y = resample_poly(y*ramp((.72-t)/.115)[:, None], 1, OS, axis=0)
    y *= .78 / np.max(np.abs(y))
    return np.rint(y*32767).astype("<i2")


if __name__ == "__main__":
    pcm = render()
    with wave.open(str(DEST), "wb") as out:
        out.setparams((2, 2, RATE, len(pcm), "NONE", ""))
        out.writeframes(pcm.tobytes())
