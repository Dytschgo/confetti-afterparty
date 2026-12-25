"""Original authored C07 cues. Python 3, NumPy, SciPy. No sampled audio."""
import os
for key in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[key] = "1"

from hashlib import sha256
from pathlib import Path
import wave
import numpy as np
from scipy.signal import resample_poly

RATE = 32000
OUT = Path(__file__).resolve().parents[2] / "assets/audio/machine"
TAU = np.pi * 2
# E major pentatonic. The last entry arrives two octaves above the first.
STEPS = (0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24)


def fade(x):
    x = np.clip(x, 0., 1.)
    return x*x*(3.-2.*x)


def env(x, attack, decay):
    u = np.maximum(x, 0.)
    return fade(u/attack) * np.exp(-u/decay)


def sweep(x, hz, offset, tau):
    u = np.maximum(x, 0.)
    return TAU * (hz*u + offset*tau*(-np.expm1(-u/tau)))


def bell(x, hz, life, index):
    p = TAU*hz*x
    return env(x, .0014, life) * (
        np.sin(p + index*np.sin(1.497*p)*np.exp(-np.maximum(x, 0.)*61))
        + .19*np.sin(2.013*p) + .09*np.sin(3.032*p))


def motor(t, n, grit):
    # Two spring contacts like the front desk, a pitched stamp and a fitted rotor.
    k = (n-1)/10
    f = 329.628 * 2**(STEPS[n-1]/12)
    y = env(t,.0007,.008) * (.46*np.sin(TAU*790*t) + .23*grit)
    y += .21*bell(t-.018,575,.007,.26)
    y += .65*bell(t-.031, f, .039+.019*k, .18+.64*k)
    y += .32*bell(t-.065, f*1.5, .038+.025*k, .11)
    # Spin-up develops from the small cartridge into a double turbine and deeper drive.
    u = t-.009
    p = sweep(u, 125+90*k, -66-49*k,.038)
    y += (.14+.29*k)*env(u,.006,.041+.047*k)*np.sin(p+.75*k*np.sin(2*p))
    if n >= 4:
        y += .16*env(u,.014,.075)*np.sin(2.013*p + np.sin(p*1.5))
    if n >= 6:
        y += .16*bell(t-.091, f*.75,.044,.36)
    if n >= 8:
        # Aurora: split ice partials. Bellows: chuff. Tide: rolling fifth.
        if n == 8:
            y += .26*bell(t-.109,2.01*f,.052,.07)
        if n == 9:
            y += env(t-.102,.004,.024)*(.34*grit+.32*np.sin(p/2))
        if n == 10:
            y += .33*env(t-.095,.011,.064)*np.sin(sweep(t-.095,659,-310,.055))
        # Void: second latch bites, air folds downward then answers above.
        if n == 11:
            v = t-.119
            d = sweep(v,73.42,1020,.012)
            y += .58*env(v,.0017,.052)*np.sin(d+.67*np.sin(2*d))
            y += .28*bell(t-.163,1975.53,.044,.55)
    return y*(1+.55*k)


def burst(t, n, grit, magnet):
    k = (n-1)/3
    if magnet:
        # Opposing fields converge on B, then a descending pair of glass fifths.
        y = .08*grit*env(t,.007,.037)
        for sign in (-1,1):
            p = sweep(t, 493.88, sign*(276+84*k), .031+.01*k)
            y += .32*env(t,.004,.111)*np.sin(p+.22*np.sin(2.02*p))
        for i in range(n+1):
            y += (.33-.021*i)*bell(t-.057-.039*i, 1975.53*2**(-i*7/12),.047,.43)
        y += (.22+.19*k)*env(t-.071,.009,.071)*np.sin(sweep(t-.071,164.81,220,.035))
    else:
        # Chamber exhaust, compressed falling strike and rising induction rasp.
        p = sweep(t, 82.407, 786+348*k,.014)
        y = env(t,.0013,.065)*(.62*np.sin(p+.73*np.sin(2*p))+.10*grit)
        v = t-.042
        h = sweep(v, 329.63+329.63*k, -213-301*k, .066)
        y += (.29+.11*k)*env(v,.023,.109)*np.sin(h+.69*np.sin(2*h))
        for i in range(n):
            x = t-.081-.047*i
            y += .25*env(x,.001,.028)*np.sin(sweep(x,164.81*(1+i*.5),455,.008))
    return y*(1.18+.52*k)


def render(name, n):
    receipt = name == "motor"
    seconds = .205+.015*n if receipt else .30+.037*n
    # Antialias the nonlinear attack before PCM quantization.
    t = np.arange(2*round(seconds*RATE))/(2*RATE)
    rng = np.random.default_rng({"motor":110,"overdrive":210,"magnet":310}[name]+n)
    grit = rng.standard_normal(t.size)
    grit = np.convolve(grit,[.25,.5,.25],"same")
    y = motor(t,n,grit) if receipt else burst(t,n,grit,name=="magnet")
    y = resample_poly(np.tanh(y),1,2)
    y *= fade(t[::2]/.00045)*fade((seconds-t[::2])/.035)
    y[0] = y[-1] = 0.
    target = (-13.8+.23*(n-1)) if receipt else (-14.1+.5*(n-1))
    y *= 10**(target/20) / np.max(np.abs(resample_poly(y,4,1)))
    pcm = np.rint(y*32767).astype("<i2").tobytes()
    with wave.open(str(OUT/f"{name}_{n}.wav"),"wb") as w:
        w.setparams((1,2,RATE,0,"NONE","not compressed"))
        w.writeframes(pcm)
    print(name,n,sha256(pcm).hexdigest())


if __name__ == "__main__":
    OUT.mkdir(parents=True,exist_ok=True)
    for name,count in (("motor",11),("overdrive",4),("magnet",4)):
        for n in range(1,count+1):
            render(name,n)
