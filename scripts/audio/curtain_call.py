"""Rebuild the original, short Rift Tear mix for the comparison viewer.

For the current mix, use rift_tear_ex.py --stems and rift_tear_long_echo.py.
Pass the private source folder and a separate output directory. Requires
numpy, scipy and soundfile. All rendering is offline file I/O.
"""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
import numpy as np
import soundfile as sf
from scipy import signal

SR = 48000
NAME = "04 - Rift Tear.wav"
ROLES = {
    "burst_1": ("Burst", 30, 3), "burst_2": ("Burst", 30, 3),
    "burst_3": ("Burst", 30, 3), "charge": ("Charge", 60, None),
    "reload": ("Reload", 84, None),
    "finale": ("Finale", 72, 6), "recover": ("Recover", 36, None),
}
# Reload is a standalone cue. It draws paper in and has no release marker.
RELOAD = {"open":6,"folds":[15,25,33,40,46,51,55,58],"seal":64,"glint":72}


def db(linear):
    return round(20 * np.log10(max(1e-9, float(linear))), 3)


def rms(x):
    return max(1e-9, np.sqrt(np.mean(x*x)))


def unit(x):
    return x / rms(x)


def band(x, a, b):
    filt = signal.butter(3, (a,b), fs=SR, btype="bandpass", output="sos")
    return signal.sosfilt(filt,x,axis=0)


def read(path):
    x, rate = sf.read(path, always_2d=True)
    return x if rate == SR else signal.resample_poly(x,SR,rate,axis=0)


def rescan(x, positions):
    return np.column_stack([np.interp(positions,np.arange(len(x)),c,left=0,right=0) for c in x.T])


def tail(x, seconds, attack=.003):
    n = np.arange(len(x)) / SR
    lead = np.clip(n/attack,0,1)
    end = np.clip(n[::-1]/seconds,0,1)
    return x * np.sin(np.pi*.5*lead*end)[:,None]**2


def render(x, target_rms):
    y = unit(x)*target_rms
    high = np.max(np.abs(signal.resample_poly(y,4,1,axis=0)))
    y *= min(1.0,10**(-5.5/20)/max(1e-9,high))
    return np.rint(y*32767).astype("<i2")


def alternate(main, texture, ratio, colour):
    # Pivot pitch and timbre on the same attack sample in every take.
    n = np.arange(24000)
    shift = (n-2400)*ratio
    take = rescan(main,2400+shift)
    tear = rescan(texture,1050+shift)
    tear[:2400]=0
    tear[2400:2448]*=np.linspace(0,1,48)[:,None]
    take += colour * band(take,160,700)
    take += .115*rms(main)*unit(band(tear,410,6700))
    return render(tail(take,.072),rms(main))


def wind_up(texture, accent):
    # Pull a backwards fragment of the tear into a gradually tightening
    # swirl. The last frame hands over to the finale's intake, without
    # introducing a second impact or a tonal jingle.
    t = np.arange(SR)/SR
    u = t[:,None]
    speed = t*.54 + .39*t*t
    torn = rescan(texture,SR*(1.015-speed))
    pressure = rescan(accent,SR*(1.10-speed))
    rotor = (2*np.pi*(52*t+26*t**2+15*t**3))[:,None]
    spin = np.sin(rotor)+.44*np.sin(rotor*2.01)+.26*np.sin(rotor*4.024)
    fold = .8+.20*np.cos(2*np.pi*(3*u+6*u*u+2*u**4))
    x = .65*unit(band(torn,180,2850))*fold+.50*unit(band(pressure,38,520))
    x += .66*unit(spin)*(.32+.68*u)
    x *= (.05 + .95*u**1.8)
    return render(tail(band(x,31,6000),.052,.044),.055)


def settle(texture,accent):
    # Use the receding fibres only. No replay of the original crack.
    t = np.arange(int(SR*.6))/SR
    s = (.96*t-.49*t**2)
    torn = rescan(texture,SR*(.305+s))
    paper = rescan(accent,SR*(.43+s))
    rasp = unit(band(torn,235,3600))
    hum = unit(band(paper,45,330))
    x = (.66*rasp+.84*hum)*np.exp(-t[:,None]*4.5)
    return render(tail(band(x,35,4900),.135,.021),.036)


def refill(texture, accent):
    """The same rip folds back on itself. Eight curls tighten, then a seal."""
    count = ROLES["reload"][1]*800
    t = np.arange(count)/SR
    rng = np.random.default_rng(0xCCE104)
    def stereo(x,pan):
        return x * np.column_stack([np.sqrt(1-pan),np.sqrt(1+pan)])

    def bell(frame,partials,pan):
        u = np.maximum(t-frame/60,0)
        y = np.zeros_like(u)
        for hz, weight, decay in partials:
            y += weight*np.sin(2*np.pi*hz*u)*np.exp(-u/decay)
        y *= np.minimum(u/.0013,1)
        return stereo(y[:,None],np.full_like(t,pan))

    # A glass edge lifting, followed by the choice-04 fibres in reverse.
    turn = np.clip((t-6/60)/.91,0,1)
    angle = 2*np.pi*(.72*turn+1.9*turn**2)
    pressure = unit(band(rescan(accent,SR*(1.12-.91*turn)),50,460))
    reverse = unit(band(rescan(texture,SR*(1.116-.62*turn-.464*turn**2)),180,6900))
    swell = np.interp(t,[0,.005,.095,.1,.19,.57,.94,1.005,1.024,1.40],
                        [0,.012,.13,.08,.18,.35,.80,.98,0,0])[:,None]
    phase = (2*np.pi*(42*t+33*t*t+15*t**3))[:,None]
    spin = np.sin(phase)+.37*np.sin(2.02*phase)+.11*np.sin(3.97*phase)
    x = (.38*pressure+.34*spin+.52*stereo(reverse,.54*np.sin(angle)))*swell
    x += bell(RELOAD["open"],[(319,.68,.043),(782,.44,.07),(2116,.52,.091),
                               (3622,.31,.039)],-.24)
    x += bell(8,[(547,.35,.052),(1594,.29,.13),(2753,.22,.07)],.35)
    # Small individual folds cross the stereo field faster and faster.
    for i,frame in enumerate(RELOAD["folds"]):
        start = 800*frame
        n = int((.091-i*.0055)*SR)
        u = np.arange(n)/SR
        curl = rescan(texture,SR*(.04+i*.063+u*(1.33+.115*i)))
        fizz = rng.standard_normal((n,1))
        paper = .65*unit(band(curl,1160,7100))+.35*unit(band(fizz,630,5500))
        paper += .31*np.sin(2*np.pi*(324+i*57)*u)[:,None]
        paper *= (np.minimum(1,u/.0015)*np.exp(-u/(.013-i*.0005)))[:,None]
        x[start:start+n] += (.33+i*.021)*stereo(paper,np.full(n,(-1)**i*.46))
    # Break for ~40 ms, then a single low, short, positive closure. Keep the
    # original Luna impact down the middle. Let its glass overtones spread.
    seal = RELOAD["seal"]*800
    x[seal-1750:seal-880] *= np.linspace(1,0,870)[:,None]
    x[seal-880:seal] = 0
    u = np.arange(count-seal)/SR
    crack = unit(band(rescan(texture,SR*(.018+1.52*u)),145,7600))
    body = unit(band(rescan(accent,SR*(.10+1.18*u)),40,1400))
    thunk = np.sin(2*np.pi*(51*u+2.04*(1-np.exp(-u/.014))))[:,None]
    closure = .76*crack*np.exp(-u[:,None]/.036) + .84*body*np.exp(-u[:,None]/.083)
    closure += 1.29*thunk*np.exp(-u[:,None]/.096)
    x[seal:] += closure*np.minimum(u[:,None]/.00048,1)
    x += bell(RELOAD["seal"],[(367,.86,.033),(1102,.53,.047),(2851,.42,.069)],.08)
    x += bell(RELOAD["glint"],[(1468,.23,.052),(3011,.14,.04)],.33)
    x = band(np.tanh(x*1.13),32,9900)
    return render(tail(x,.084,.006),.081)


def build(root, dest):
    dest.mkdir(parents=True,exist_ok=True)
    audio = dest / "audio"
    audio.mkdir(exist_ok=True)
    burst = root / "masters" / "Burst" / NAME
    finale = root / "masters" / "Finale" / NAME
    # First take and full release are bit-for-bit the player's choices.
    shutil.copyfile(burst, audio/"burst_1.wav")
    shutil.copyfile(finale,audio/"finale.wav")
    clean = read(burst)
    texture = read(root/"eleven"/"04.mp3")
    accent = read(root/"luna_b"/"04.wav")
    for key,pcm in {
        "burst_2":alternate(clean,texture,1.044,-.18),
        "burst_3":alternate(clean,texture,.947,.26),
        "reload":refill(texture,accent),
        "charge":wind_up(texture,accent),
        "recover":settle(texture,accent)
    }.items():
        sf.write(audio/(key+".wav"),pcm,SR,subtype="PCM_16")
    entries, reel, offsets = {}, [], {}
    for key in ("burst_1","burst_2","burst_3","reload","charge","finale","recover"):
        action,frames,hit = ROLES[key]
        path = audio / (key+".wav")
        x = read(path)
        if x.shape != (frames*800,2):
            raise ValueError(f"Wrong frame count for {key}")
        info = {"action":action,"frames":frames,"samples":len(x),"release_frame":hit,
                "release_sample":None if hit is None else hit*800,
                "estimated_peak_dbtp":db(np.max(np.abs(signal.resample_poly(x,4,1,axis=0)))),
                "rms_dbfs":db(rms(x)),"sha256":hashlib.sha256(path.read_bytes()).hexdigest()}
        if key == "reload":
            info["markers"] = RELOAD
            info["seal_sample"] = RELOAD["seal"]*800
        entries[key] = info
        print(key,info["samples"],info["estimated_peak_dbtp"],info["rms_dbfs"])
        pause = {"burst_1":.12,"burst_2":.12,"burst_3":.12,"reload":.18,"charge":.23}.get(key,0)
        reel.append(np.zeros((round(SR*pause),2)))
        offsets[key] = sum(len(item) for item in reel)
        reel.append(x)
    sf.write(dest/"04 - Rift Tear - Full sequence.wav",np.concatenate(reel),SR,subtype="PCM_16")
    report = {"pick":"04 Rift Tear","rate":SR,"channels":2,"fps":60,
              "cues":entries,"sequence_start_samples":offsets}
    (dest/"cues.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("root",type=Path)
    parser.add_argument("dest",type=Path)
    args=parser.parse_args()
    build(args.root,args.dest)
