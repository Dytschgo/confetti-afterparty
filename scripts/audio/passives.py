"""Render the six passive one-shots with NumPy and SciPy. No samples required."""
import os
from pathlib import Path
import wave

for key in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[key] = "1"

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt

OUT = Path(__file__).resolve().parents[2] / "assets/audio/passives"
RATE = 24000
FS = 2 * RATE
TAU = 2 * np.pi
# Seconds, reconstructed peak in dBFS, noise seed.
CUES = {
    "overdrive": (.565, -7.0, 1820),
    "shock": (.455, -6.0, 1821),
    "supernova": (.535, -7.0, 1822),
    "disco_ball": (.465, -9.0, 1823),
    "magnet": (.465, -9.0, 1824),
    "time_warp": (.555, -6.0, 1825),
}


def fade(x):
    x = np.clip(x, 0, 1)
    return x*x*(3 - 2*x)


def hit(x, decay, rise=.0008):
    return fade(x/rise) * np.exp(-np.maximum(x, 0)/decay)


def phase(x, start, end, life):
    """Integrate an exponential change in speed."""
    x = np.maximum(x, 0)
    return TAU * (end*x - (start-end)*life*np.expm1(-x/life))


def render(name):
    seconds, peak, seed = CUES[name]
    rng = np.random.default_rng(seed)
    t = np.arange(round(seconds*FS)) / FS
    mix = np.zeros((len(t), 2))

    def add(sound, pan=0.):
        mix[:, 0] += sound*np.sqrt(1-pan)
        mix[:, 1] += sound*np.sqrt(1+pan)

    def air(low, high):
        band = butter(2, (low, high), fs=FS, btype="bandpass", output="sos")
        y = sosfilt(band, rng.standard_normal(len(t)))
        return y/y.std()

    if name == "overdrive":
        # Clutch bite, then rotating blades and two whistling air inlets.
        add(hit(t, .027) * (.6*np.sin(phase(t, 1080, 133, .008)) + .24*air(800, 4300)))
        rotor = phase(t, 10, 67, .148)
        blades = phase(t, 95, 864, .157)
        rush = fade(t/.084)*fade((.55-t)/.247)
        add(rush * (.21*np.sin(blades + .7*np.sin(rotor)) + .15*np.sin(3.03*rotor)))
        for side in (-1, 1):
            gust = .72 + .28*np.sin(rotor + side)
            add(rush * gust * (.105*air(960, 6400) + .066*np.sin((2.02+.01*side)*blades)), .64*side)
    elif name == "shock":
        # A diaphragm cracks open. A broader pressure front rolls out behind it.
        body = phase(t, 411, 64, .024)
        add(.93*hit(t, .092) * (np.sin(body) + .31*np.sin(2.16*body)))
        add(.47*hit(t, .013) * air(590, 6400))
        for side in (-1, 1):
            x = t - .021 - .004*side
            add(hit(x, .11, .042) * (.43*air(68, 285) + .19*air(440, 1340)), side*fade(t/.14)*.8)
    elif name == "supernova":
        # Three inward collapses, split by tiny, irregular electrical snaps.
        for at, pan, size in ((.047, 0, 1.), (.156, -.60, .84), (.258, .6, .72)):
            x = t - at
            add(.27*hit(-x, .019) * air(600, 5000), pan)
            add(size*hit(x, .056) * (np.sin(phase(x, 758, 96, .012)) + .34*air(145, 1320)), pan)
            for _ in range(11):
                arc = x - rng.uniform(.002, .12)
                add(.23*hit(arc, .005)*air(1600, 8600), rng.uniform(-.8, .8))
    elif name == "disco_ball":
        # A spinning facet scatters small, inharmonic glass impacts.
        for i in range(18):
            at = .003 + .291*(i/18)**1.5 + rng.uniform(-.002, .002)
            x = t - at
            p = TAU*rng.uniform(1100, 3140)*x
            glass = np.sin(p) + .49*np.sin(1.637*p) + .22*np.sin(2.794*p)
            edge = .23*hit(x, .004)*air(2900, 8100)
            add((edge + hit(x, rng.uniform(.023, .068))*glass)*(.7-at), .76*np.sin(at*39))
    elif name == "magnet":
        # Two coils close on the centre, followed by a steel keeper snapping home.
        pull = fade(t/.012)*fade((.21-t)/.028)
        for side, start in ((-1, 119), (1, 1920)):
            p = phase(t, start, 467, .052)
            add(.45*pull*np.sin(p + .75*np.sin(2.13*p)), .83*side*fade((.197-t)/.186))
        for at, gain in ((.189, 1.), (.213, .48)):
            x = t - at
            p = TAU*764*x
            add(gain*hit(x, .044) * (np.sin(p) + .39*np.sin(3.417*p) + .21*np.sin(5.837*p)))
            add(gain*hit(x, .014) * (.4*air(360, 6100) + .91*np.sin(phase(x, 624, 125, .006))))
    elif name == "time_warp":
        # Reverse escapement ticks accelerate, pulling a breath into the last stop.
        add(.13*hit(.457-t, .157)*air(360, 2400))
        for i, at in enumerate((.028, .183, .299, .380, .432, .462)):
            x = at - t
            tick = np.sin(TAU*859*x) + .55*np.sin(TAU*2974*x)
            gear = .55*hit(x, .007)*air(1000, 6900) + .2*hit(x, .021)*air(180, 980)
            add(gear + .52*hit(x, .014)*tick, (-1)**i*.38)
        add(.59*hit(t-.46, .021)*np.sin(phase(t-.46, 1450, 121, .012)))
    else:
        raise ValueError(name)

    # Smooth the ends and limit at twice the output rate before downsampling.
    mix = np.tanh(mix) * (fade(t/.001) * fade((seconds-t)/.066))[:, None]
    y = resample_poly(mix, 1, 2, axis=0)
    y[[0, -1]] = 0
    y *= 10**(peak/20) / np.max(np.abs(resample_poly(y, 4, 1, axis=0)))
    return np.rint(y*32767).astype("<i2")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for cue in CUES:
        pcm = render(cue)
        with wave.open(str(OUT / f"{cue}.wav"), "wb") as writer:
            writer.setparams((2, 2, RATE, len(pcm), "NONE", ""))
            writer.writeframes(pcm.tobytes())
