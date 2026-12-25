"""Render original Void Vacuum loops and ability cues with Python 3's standard library.

A centred F sub drives a saturated piston. Overlapping exponential sweeps
move through two sliding formants, keeping the turbine's roar in the midrange
while the fundamentals stay centred for small and mono speakers.
"""
from array import array
from hashlib import sha256
from math import cos, exp, log, sin, sqrt, tau, tanh
from pathlib import Path
import struct
import sys
import wave

DEST = Path(__file__).resolve().parents[2] / "assets/audio/void"
RATE = 32000
FRAMES = RATE * 4


def core(t):
    # All oscillators meet on the same four-second boundary. The sub stays
    # dead centre. Two serrated rotors beat against it in opposite directions.
    beat = tau * 4 * t
    pulse = (0.5 + 0.5*cos(beat + 0.45*sin(tau*t)))**3
    a = tau*43.75*t + 0.53*sin(beat) + 0.83*sin(tau*0.5*t)
    b = a + tau*0.75*t + 0.29*sin(beat*1.5)
    c = a - tau*1.25*t - 0.34*sin(beat*0.5)
    mass = 1.3*sin(a) + 0.44*sin(2*a) + 0.21*sin(3*a+0.4)
    drive = 0.71 + 0.68*pulse
    grind = sin(3*a+2.33*sin(2*a)) + 0.54*sin(5*b+3.5*sin(2*c))
    # FM sidebands bend through the low mids as the pressure pulses.
    throat = 9*a+2.7*sin(3*a+sin(b))+3.9*sin(beat)
    snarl = cos(throat) + 0.59*sin(2*throat + 1.6*sin(c))
    mid = mass + drive*(0.61*grind + 0.52*snarl)
    side = 0.33*sin(5*b+2.3*sin(c)) + 0.21*sin(8*c+sin(throat))
    return tanh(1.91*(mid+side)), tanh(1.91*(mid-side))


def lift(t):
    # Shepard turbine. A new vane is already spinning before the old one
    # fades. Glide the resonances from an "oo" to an open "ah" vowel.
    open_mouth = (0.5 - 0.5*cos(tau*t))**1.65
    formant = 410 + 530*open_mouth + 95*sin(tau*t/4)
    edge = 1100 + 720*open_mouth
    mid = side = 0.0
    for j in range(4):
        u = (t + j) % 4.0
        ratio = 2**u
        f = 53.5*ratio
        phase = tau * 53.5 * (ratio-1)/log(2) + 0.23*sin(tau*4*t)
        gain = sin(tau*u/8)**3
        tone = 0.66*sin(phase) + 0.33*sin(2*phase + 0.47*sin(phase))
        for k in range(2, 12):
            hz = k*f
            weight = 0.52*exp(-((hz-formant)/206)**2) + 0.25*exp(-((hz-edge)/324)**2)
            tone += weight*sin(k*phase + 0.12*k*cos(tau*2*t))
        mid += gain*tone
        side += gain*(0.25*tone*sin(tau*(u/4+t/4)) + 0.14*sin(3*phase+tau*1.25*t))
    # A bank of intermodulating teeth catches and releases on each loaded
    # stroke. The harmonic centre doubles the motor, with a wandering fifth.
    beat = tau*4*t
    rasp = tau*87.5*t + 0.72*sin(beat) + 0.88*sin(tau*0.5*t)
    foil = tau*131.75*t + 1.7*sin(2*rasp) + 1.3*cos(beat*0.75)
    tear = sin(7*rasp + 4*sin(foil)) + 0.57*sin(11*foil + 0.7*sin(3*rasp))
    mid += 0.52*sin(rasp) + 0.34*sin(foil) + (0.35 + 0.23*sin(beat))*tear
    side += 0.22*cos(4*foil + 2*sin(3*rasp))
    return tanh(1.69*(mid+side)), tanh(1.69*(mid-side))


def blast(t):
    if t < 0.056:
        # Reverse pressure, then a very short break just before impact.
        v = t/0.056
        intake = 0.78*v**2*min(1.0,(1.0-v)*12.0)
        a = tau*(248*t + 14100*t*t)
        mid = intake*tanh(1.6*sin(a)+0.7*sin(1.72*a))
        side = 0.26*intake*cos(1.31*a)
        return mid+side, mid-side
    x = t-0.056
    # Integrate each exponential frequency fall, down to a steady sub.
    a = tau*(41*x + 312*0.034*(1-exp(-x/0.034)))
    mass = (1.52*sin(a) + 0.82*sin(2*a + 0.4*sin(a)))*exp(-3.85*x)
    crack = tau*(792*x + 1330*0.038*(1-exp(-x/0.038)))
    rip = (sin(crack + 1.8*sin(0.73*crack)) + 0.71*sin(1.751*crack) +
           0.47*sin(2.384*crack))*exp(-25*x)
    y = max(0.0,x-0.137)
    b = tau*(53*y + 141*0.065*(1-exp(-y/0.065)))
    recoil = min(1,y/0.004)*exp(-4.4*y)*(1.14*sin(b)+0.52*sin(3*b))
    tail = tau*(77*x + 350*0.27*(1-exp(-x/0.27)))
    fall = (1-exp(-32*x))*exp(-2.48*x)
    growl = sin(tail+2.06*sin(tail*0.49)) + 0.67*sin(2.02*tail+sin(3*tail))
    width = sin(1.53*tail+0.82*sin(tail)) + 0.5*sin(3.87*tail)
    mid = tanh(1.26*(mass+recoil+0.89*rip+0.86*fall*growl))
    side = 0.38*fall*width + 0.22*exp(-23*x)*cos(1.38*crack)
    env = min(1,x/0.0008)*min(1,(1.55-t)/0.19)
    return env*(mid+side), env*(mid-side)


def wind(t):
    # Quicker chirp in the attack, glacial fifths crossing the wind on the release.
    a = tau * (98*t + 278*(t - 0.38*(1-exp(-t/0.38))))
    air = sin(a) + 0.44*sin(a*2 + sin(a*0.74)) + 0.28*sin(a*3.01)
    left = right = air * 0.38 * exp(-2.6*t)
    for j, f in enumerate((523.25, 784, 1046.5, 1568)):
        x = t - j*0.092
        if x < 0:
            continue
        b = tau*f*x
        ring = (sin(b) + 0.19*sin(2.67*b)) * (1-exp(-180*x)) * exp(-3.25*x)
        left += ring * (0.39 if j%2 else 0.86)
        right += ring * (0.86 if j%2 else 0.39)
    env = min(1,t/0.010) * min(1,(1.8-t)/0.21)
    return env*left, env*right


def write(name, osc, ceiling, seconds=4):
    # Oversample the driven loops. Three circular moving averages tame the
    # high-order saturation products without adding a transient at the join.
    oversample = 2 if seconds == 4 else 1
    samples = [sample for i in range(round(RATE*seconds*oversample))
               for sample in osc(i / (RATE*oversample))]
    if seconds == 4:
        for _ in range(3):
            samples = [(x + samples[i-2] + samples[i-4] + samples[i-6])*0.25
                       for i,x in enumerate(samples)]
        samples = [v for i in range(0,len(samples),4) for v in samples[i:i+2]]
        # Place the loop seam at a low-slope crossing in the first 10 ms.
        start = min(range(0,640,2),key=lambda i: max(
            abs(samples[i+j]-samples[i+j-2]) for j in (-2,-1,0,1)))
        samples = samples[start:] + samples[:start]
        # Saturation of asymmetric partials introduces a static component.
        # Subtract it independently on each loop, preserving the seam slope.
        means = [sum(samples[j::2])/FRAMES for j in (0,1)]
        samples = [x-means[i%2] for i,x in enumerate(samples)]
    scale = 32767 * ceiling / max(map(abs, samples))
    data = array("h", (round(sample * scale) for sample in samples))
    if sys.byteorder != "little":
        data.byteswap()
    path = DEST / (name + ".wav")
    with wave.open(str(path), "wb") as out:
        out.setparams((2, 2, RATE, FRAMES, "NONE", ""))
        out.writeframes(data.tobytes())
    # Forward sampler loop, start and end inclusive.
    with path.open("r+b") as out:
        out.seek(0, 2)
        if seconds == 4:
            out.write(struct.pack("<4s16I", b"smpl", 60, 0, 0, round(1e9 / RATE), 60, 0, 0, 0, 1, 0,
                                  0, 0, 0, FRAMES - 1, 0, 0))
        title = ("Confetti Afterparty / " + name).encode("ascii") + b"\0"
        info = b"INFO" + struct.pack("<4sI", b"INAM", len(title)) + title + b"\0"*(len(title)%2)
        out.write(struct.pack("<4sI", b"LIST",len(info))+info)
        size = out.tell()
        out.seek(4)
        out.write(struct.pack("<I", size - 8))
    print(name, sha256(path.read_bytes()).hexdigest())


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    write("core", core, 0.60)
    write("lift", lift, 0.68)
    write("blast", blast, 0.83, 1.55)
    write("wind", wind, 0.32, 1.8)
