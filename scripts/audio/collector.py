"""Original Rail Collector motor, brushes and pneumatic release. Run with NumPy."""
from pathlib import Path
import wave

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "assets/audio/collector"
RATE = 32000
TAU = 2 * np.pi
sin, exp = np.sin, np.exp


def band(t, low, high, seed):
    # Periodic noise: evaluate on integer frequency bins for seamless playback.
    rng = np.random.default_rng(seed)
    hz = np.fft.rfftfreq(len(t), 1 / RATE)
    amp = (1 - exp(-(hz / low)**4)) * exp(-(hz / high)**4)
    samples = np.fft.irfft(amp * np.exp(1j * rng.uniform(0, TAU, len(hz))))
    return samples / samples.std()


def traction(t):
    # The inverter climbs with wheel speed. Two wheelsets crossing a joint
    # make a quiet paired thump underneath the gently detuned motor.
    phase = TAU * 82.5*t + .21*sin(TAU*2*t) + .13*sin(TAU*8.5*t)
    motor = .39*sin(phase) + .21*sin(2*phase + .29) + .16*sin(3*phase)
    drive = .09*sin(6*phase + .5*sin(TAU*11*t)) + .06*sin(TAU*498*t)
    wheel = band(t, 88, 420, 191)
    thump = sum(exp(-95*(1-np.cos(TAU*(2*t-offset)))) for offset in (.15, .37))
    return (motor+drive)*(.88+.10*sin(TAU*13*t)) + (.092+.14*thump)*wheel


def brushes(t):
    # Two counter-rotating drums, alternating bristles and paper drag.
    a = TAU*17*t + .23*sin(TAU*1.5*t)
    b = TAU*17.5*t - .19*sin(TAU*2.5*t)
    teeth = (.5+.5*sin(a))**4 + (.5+.5*sin(b))**4
    growl = .29*sin(8*a + .85*sin(a)) + .21*sin(8*b) + .15*sin(16*b)
    hiss = band(t, 420, 3100, 205) + .34*band(t, 1800, 5900, 486)
    return growl + (.10+.135*teeth)*hiss + .13*sin(42*a+.6*sin(2*b))


def brake(t):
    # Valve opens, pads bite, then a softer metallic latch.
    air = band(t, 670, 4100, 89)
    vent = .58*air*(1-exp(-185*t))*exp(-12*t)
    chirp = sin(TAU*(374*t + 36*(1-exp(-18*t))))
    pads = .33*chirp*(1-exp(-70*t))*exp(-11*t)
    x = np.maximum(0,t-.082)
    click = (.76*sin(TAU*189*x) + .41*air)*(1-exp(-1700*x))*exp(-47*x)
    return (vent+pads+click)*np.clip((t[-1]-t)/.05, 0, 1)


def write(name, synth, length, peak):
    t = np.arange(round(length*RATE))/RATE
    signal = np.tanh(synth(t))
    if synth != brake:
        signal -= signal.mean()
    signal *= peak / np.max(np.abs(signal))
    if synth != brake:
        assert abs(signal[-1]-signal[0]) < .12
    samples = np.rint(signal*32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setparams((1,2,RATE,0,"NONE","not compressed"))
        f.writeframes(samples.tobytes())
    print(name, len(samples), "peak", peak, "RMS", round(float(np.std(signal)),4))


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    write("traction", traction, 2, .44)
    write("brushes", brushes, 2, .44)
    write("brake", brake, .42, .49)
