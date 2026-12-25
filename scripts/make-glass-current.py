"""Original distant call and answer, synthesized without samples. NumPy + SciPy.
Mono for spatial playback. No external samples.
"""
from pathlib import Path
import wave
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.signal import butter, sosfilt, fftconvolve

RATE = 32000
DURATION = 7.6
FILE = Path(__file__).resolve().parents[1]/"assets/audio/marine/glass-current.wav"
FILE.parent.mkdir(parents=True,exist_ok=True)
rng = np.random.default_rng(12122026)
t = np.arange(round(DURATION*RATE))/RATE

def filtered(signal, cutoff, kind="lowpass"):
    return sosfilt(butter(2, cutoff, btype=kind, fs=RATE, output="sos"), signal)

def noise(cutoff):
    x = filtered(rng.standard_normal(t.size), cutoff)
    return x/np.std(x)

def call(start, length, notes, answer=False):
    u = np.clip((t-start)/length,0,1)
    contour = PchipInterpolator(*zip(*notes))(u)
    # Irregular small fluctuations in pitch and amplitude travel together.
    tremor = np.sin(2*np.pi*(2.35*t+0.07*np.sin(6.0*t)))
    breath = noise(5)
    pitch = contour*(1+0.006*tremor+0.0024*breath+0.001*noise(70))
    phase = 2*np.pi*np.cumsum(pitch)/RATE
    env = PchipInterpolator([0,.09,.27,.51,.64,.77,.93,1],
        [0,.24,.87,1,.75,.64,.12,0])(u)
    env *= 1+0.032*breath+0.026*tremor
    result = 0.0
    for harmonic in range(1,10):
        hz = pitch*harmonic
        chest = np.exp(-0.5*((hz-(275+75*u))/115)**2)
        cry = np.exp(-0.5*((hz-(660-150*u))/146)**2)
        weight = (0.41+0.55*chest+0.31*cry)/(harmonic**1.5)
        result += weight*np.sin(phase*harmonic+0.29*harmonic+0.025*noise(18))
    # Brief split register at the bend, fading into suspended water noise.
    result += (0.055 if answer else 0.095)*np.sin(phase/2)*np.sin(np.pi*u)**3
    result += 0.016*filtered(noise(710),155,"highpass")
    return env*result

def space(signal, distance):
    direct = filtered(signal, 1050 if distance else 1680)
    impulse = np.zeros(int(RATE*2.15))
    for delay,strength in ((.069,.18),(.142,.105),(.296,.085),(.49,.041)):
        impulse[int((delay+rng.uniform(-.008,.008))*RATE)] += strength
    time = np.arange(impulse.size)/RATE
    impulse += rng.normal(size=time.size)*np.exp(-2.46*time)*(time>.046)*0.0043
    reflected = fftconvolve(filtered(direct,760),impulse)[:t.size]
    return direct+reflected*(1.45 if distance else 1.0)

voice = call(.05,3.38,[(0,106),(.14,138),(.32,153),(.43,185),(.52,181),(.7,132),(.86,104),(1,88)])
answer = call(3.35,2.2,[(0,234),(.16,261),(.39,292),(.58,278),(.71,228),(.89,190),(1,179)],True)
mix = space(voice,False)+.43*space(answer,True)
mix *= np.clip((DURATION-t)/0.25,0,1)
mix *= 10**(-13/20)/np.max(np.abs(mix))
pcm = np.round(mix*32767).astype("<i2")
with wave.open(str(FILE),"wb") as output:
    output.setparams((1,2,RATE,0,"NONE","NONE"))
    output.writeframes(pcm.tobytes())
with wave.open(str(FILE),"rb") as src:
    decoded = np.frombuffer(src.readframes(src.getnframes()),dtype="<i2")/32768
    assert decoded.shape == mix.shape and np.max(abs(decoded[[0,-1]])) < 1e-4
    assert np.max(abs(decoded)) < 0.23
    for begin,end in [(0,3.35),(3.35,5.55),(5.55,7.6)]:
        section=decoded[int(begin*RATE):int(end*RATE)]
        print(begin,end,"peak/rms dBFS",20*np.log10([np.max(abs(section)), np.sqrt(np.mean(section**2))]))
