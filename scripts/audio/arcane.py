"""Render four original Shockwave inscriptions and the optional Sunfire finish. Python, NumPy and SciPy.

The common pressure break and three strike times follow pulse_iris.gd.
Each file contains the entire effect so repeated casts cannot stack voices.
"""
from pathlib import Path
from hashlib import sha256
import wave

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt

RATE = 32000
OVERSAMPLE = 4
DEST = Path(__file__).resolve().parents[2] / "assets/audio/arcane"
STRIKES = (0.056, 0.193, 0.300)
LENGTHS = (1.10, 1.30, 1.55, 1.80)


def ramp(x):
    return np.clip(x, 0.0, 1.0)


def drop(x, root, bend, tau):
    return 2*np.pi*(x*root + bend*tau*(1 - np.exp(-x/tau)))



def crown(y, t, gilded):
    # Work in the original 4x oversampled domain. Carve a brief vacuum
    # immediately before the third downbeat, then lean into the hammer.
    pi2 = 2*np.pi
    hit = STRIKES[2]
    u = np.maximum(t-hit, 0.)
    notch = ramp((t-hit+.043)/.032)*ramp((hit-t)/.002)
    hammer = ramp(u/.0012)*np.exp(-u*13.)
    bed = y * (1-.53*notch[:,None])
    # A falling tuned strike, with mid-band harmonics for small speakers.
    phi = drop(u, 123.47, 1230, .017)
    punch = np.sin(phi + .81*np.sin(2.02*phi)) + .36*np.sin(2.98*phi)
    bed += (.30*hammer*punch)[:,None]
    if gilded:
        # Hammer + E6/B5/E5. Six sympathetic partials for the six rays.
        for i,(start,key) in enumerate(((hit,12),(.394,7),(.502,0))):
            v = np.maximum(0.,t-start)
            phase = pi2*659.255*2**(key/12)*v
            env = ramp(v/.0015)*np.exp(-v*(11-2*i))
            note = np.sin(phase+.68*np.sin(2.71*phase)*np.exp(-v*50))
            note += .27*np.sin(2.013*phase)+.14*np.sin(3.91*phase)*np.exp(-v*12)
            bed[:,i%2] += .49*note*env
            bed[:,1-i%2] += .34*note*env
        for i in range(6):
            a = pi2*(247.+i*36)*u + 2.6*np.sin(pi2*42*u)
            bed[:,i%2] += .082*hammer*np.sin(a)
    press = ramp((t-STRIKES[0])/.002)*ramp((hit+.106-t)/.052)
    drive = 1.33 + .47*press + 1.08*hammer
    return .78*np.tanh(drive[:,None]*bed)


def render(tier, gilded=False):
    fs = RATE * OVERSAMPLE
    duration = LENGTHS[tier-1]
    t = np.arange(round(duration*fs)) / fs
    rng = np.random.default_rng(1484+tier)
    sin, exp = np.sin, np.exp

    def noise(lo, hi):
        band = butter(2, (lo,hi), btype="bandpass", fs=fs, output="sos")
        n = sosfilt(band, rng.standard_normal(len(t)))
        return n/n.std()

    # The nozzle pinches shut, leaving a breath of silence before the hit.
    sweep = 2*np.pi*(231*t + (14600+2100*tier)*t*t)
    pre = (sin(sweep + .9*sin(.51*sweep)) + .27*noise(500,4400))
    pre = .58*np.tanh(pre)*ramp(t/.051)**2*ramp((.050-t)/.004)
    # Each larger circle resonates deeper, down to E1 at the final tier.
    root = (69.296,55.0,46.25,41.203)[tier-1]
    grit = noise(180,2700)
    mass = np.zeros_like(t)
    rip = np.zeros_like(t)
    strikes = STRIKES[:1 if tier == 1 else 3 if tier == 4 else 2]
    for j, offset in enumerate(strikes):
        x = np.maximum(0,t-offset)
        hit = ramp(x/.0008)
        strength = (1.0,.72,.93)[j]
        phase = drop(x,root,298-65*j,.023+.004*j)
        boom = sin(phase)+.38*sin(2*phase+.75*sin(phase))+.22*sin(3*phase)
        mass += strength*hit*boom*exp(-x*(9.0-tier))
        # A bright glass fracture followed by the lower plasma lash.
        cut = drop(x,183+92*j,2180-405*j,.033+.006*tier)
        flash = sin(cut+1.13*sin(.72*cut))+.58*sin(1.94*cut)+.46*grit
        rip += strength*hit*(flash*exp(-x*21)+.69*noise(1300,7350)*exp(-x*66))

    x = np.maximum(0,t-STRIKES[0])
    throat = drop(x,root*2,486,.078+.023*tier)
    depth = .72*tier
    growl = sin(throat+depth*sin(1.491*throat)+.41*sin(4.41*throat))
    growl += .48*sin(3.01*throat+1.1*sin(2*throat))+.19*grit
    growl *= ramp(x/.021)*exp(-x*(5.6-.41*tier))
    core = np.tanh(2.24*mass+.93*rip+(.55+.27*tier)*growl)
    core = pre+.80*core+.20*np.tanh(2.7*mass)

    # A glass fifth, then an octave, a bright pentatonic run and a
    # descending answer. Pairs answer across the room, with centred bass.
    notes = [(0.056,0),(.112,7)]
    if tier >= 2:
        notes += [(.193,12)]
    if tier >= 3:
        notes += [(.245,16),(.302,19),(.359,24)]
    if tier == 4:
        notes += [(.419,19),(.474,12),(.532,7),(.590,0)]
    harp = np.zeros((len(t),2))
    for j,(offset,note) in enumerate(notes):
        u = np.maximum(0,t-offset)
        f = 493.883*2**(note/12)
        a = 2*np.pi*f*u
        glass = sin(a + 1.3*sin(2.01*a)*exp(-u*39))
        glass += .24*sin(2.69*a)*exp(-u*12) + .21*sin(1.006*a)
        glass *= ramp(u/.002)*exp(-u*(6.2+.10*note))*(.82**(note/12))
        harp[:,j%2] += glass
        harp[:,1-j%2] += .45*glass

    # Higher tiers gain a pitched tail tracking the closing seal.
    plume = noise(730,4900)*ramp(x/.05)*exp(-x*4.1)
    if tier >= 3:
        a = drop(x,246.94,1710,.205)
        plume += .55*sin(a + .8*sin(.67*a))*ramp(x/.23)*exp(-x*2.95)
    bright = sosfilt(butter(2,320, btype="highpass",fs=fs,output="sos"),core)
    stereo = []
    for channel, delays in enumerate(((.017,.042,.094),(.022,.051,.118))):
        diff = sum(g*np.roll(bright,round(sec*fs))*ramp((x-sec)/.003)
                   for g,sec in zip((.24,-.15,.12),delays))
        tone = harp[:,channel]
        tone += .25*np.roll(tone,round(.174*fs))*ramp((x-.174)/.006)
        stereo.append(np.tanh(1.20*core + diff + .42*tone + .10*plume))
    y = np.column_stack(stereo)
    if tier == 4:
        y = crown(y,t,gilded)
    y = sosfilt(butter(2,23,btype="highpass",fs=fs,output="sos"),y,axis=0)
    y = resample_poly(y*ramp((duration-t)/.17)[:,None],1,OVERSAMPLE,axis=0)
    y *= (.70 + .018*tier) / np.max(np.abs(y))
    if tier == 4:
        y *= min(1.,.772/np.max(np.abs(resample_poly(y,4,1,axis=0))))
    return np.rint(y*32767).astype("<i2")


if __name__ == "__main__":
    DEST.mkdir(parents=True,exist_ok=True)
    for level, gilded in [(1,False),(2,False),(3,False),(4,False),(4,True)]:
        pcm = render(level,gilded)
        path = DEST / ("sunfire.wav" if gilded else f"seal_{level}.wav")
        with wave.open(str(path),"wb") as out:
            out.setparams((2,2,RATE,len(pcm),"NONE",""))
            out.writeframes(pcm.tobytes())
        print(level,sha256(path.read_bytes()).hexdigest())
