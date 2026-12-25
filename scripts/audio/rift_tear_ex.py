"""Rift Tear EX. Build the seven 60 fps cues and an audio-only sequence.

python rift_tear_ex.py input/ dest/ [--stems]
input/eleven/04.mp3 and input/luna_b/04.wav are the selected original sources.
Offline file synthesis with NumPy, SciPy and SoundFile. No device or remote calls.
"""
import argparse
from pathlib import Path
import hashlib
import json
import numpy as np
import soundfile as sf
from scipy import signal, ndimage

SR, FPS, OS = 48000, 60, 96000
TAU = 2*np.pi
MARKS = {"open":6,"folds":[15,25,33,40,46,51,55,58],"seal":64,"glint":72}
CLIPS = {
    "burst_1": ("Burst",30,3), "burst_2": ("Burst",30,3), "burst_3": ("Burst",30,3),
    "reload": ("Reload",84,None), "charge": ("Charge",60,None),
    "finale": ("Finale",72,6), "recover": ("Recover",36,None),
}
# Relative mix at unity. Leave room for music and speech in the world bus.
LOUD = {"burst_1":-15.9,"burst_2":-16,"burst_3":-15.8,"reload":-17.8,
        "charge":-19.9,"finale":-14.0,"recover":-23.0}
PEAK_CEILING = -3.2

def gain(db):
    return 10**(db/20)

def db(x):
    return float(20*np.log10(max(x,1e-10)))

def rms(x):
    return float(np.sqrt(np.mean(np.square(x))))

def norm(x):
    return x / max(1.e-6,rms(x))

def peak(x):
    return float(np.max(np.abs(signal.resample_poly(x,4,1,axis=0))))

def loudness(x):
    # Short clip approximation using K weighting and gated 400 ms windows.
    x = signal.lfilter([1.53512486,-2.69169619,1.19839281],[1,-1.69065929,.73248077],x,axis=0)
    x = signal.lfilter([1,-2,1],[1,-1.99004745,.99007225],x,axis=0)
    e = np.sum(x*x,axis=-1)
    blocks = np.array([np.mean(e[j:j+19200]) for j in range(0,len(e)-19200+1,4800)])
    blocks = blocks[blocks>1.17e-7]
    return -.691+10*np.log10(blocks[blocks>=blocks.mean()*.1].mean())

def env(t,*points):
    times,levels = zip(*points)
    return np.interp(t,times,levels)

def phase(hz):
    return np.cumsum(hz)*(TAU/OS)

def ease(t):
    return np.sin(np.clip(t,0,1)*(np.pi/2))**2

def filt(x,hz,kind="bandpass",order=3,rate=OS):
    return signal.sosfilt(signal.butter(order,hz,kind,fs=rate,output="sos"),x,axis=0)

def mono(x):
    return np.mean(x,axis=1) if x.ndim==2 else x

def place(x,pan=0.):
    if x.ndim==1:
        x = np.column_stack([x,x])
    return x*np.stack([np.sqrt(1-pan),np.sqrt(1+pan)],axis=-1)

def timed(x,e):
    return x*e[:,None] if x.ndim==2 else x*e

def warp(x,seconds):
    return np.stack([np.interp(seconds*OS,np.arange(len(c)),c,left=0,right=0) for c in x.T],axis=1)

def growl(f0,envelope,depth,rake=1.):
    """A pair of moving, skewed saw stacks with a shared low carrier.

    The carriers track each other on attack and fan out on the falling edge.
    Cross-modulation raises the midband without a separate ringing overtone.
    """
    p = phase(f0)
    v = phase(f0*(1.994+.16*np.cos(.018*p))) + .9*np.sin(p*.49)
    offset = depth*(np.sin(v)*.75 + np.sin(2*v)*.16 + np.sin(p*3.026)*.13)
    channels = []
    for side in (-1,1):
        a = p + offset*rake
        b = p*(1+side*.0145) + .34*np.sin(1.997*p+offset)+.26*side
        c = p*(2+side*.023) + .6*offset + .73*side
        d = p*(2.994-side*.038) + .41*offset
        def saw(q):
            return np.arctan2(.93*np.sin(q),1.+.93*np.cos(q))
        raw = .77*saw(a)+.65*saw(b)+.55*saw(c)+.32*saw(d)
        channels.append(np.tanh(1.9*raw+.31*np.sin(a*2)))
    x = np.column_stack(channels)
    x = filt(x,[102,5200])
    y = .56*filt(x,[260,1070],order=2)+.26*filt(x,[1270,2760],order=2)
    return timed(norm(x+y),envelope)

def smudge(x,span,seed):
    """Short, dark and diffuse. Keep the front edge in the dry signal."""
    rng=np.random.default_rng(seed)
    n=int(span*OS)
    t=np.arange(n)/OS
    stereo=[]
    for side in (0,1):
        h=rng.standard_normal(n)*np.exp(-5.1*t/span)*ease(t/.009)
        h[:int(.019*OS)]=0
        h/=np.linalg.norm(h)
        dry=filt(x[:,side],[174,3590],order=2)
        stereo.append(signal.fftconvolve(dry,h)[:len(dry)])
    return np.stack(stereo,axis=1)

def thump(u,pitch,decay,bend=1.):
    # Short descending punch into the sub. Asymmetry adds a second octave
    # so the impact survives a pair of small speakers.
    q=TAU*(pitch*u+bend*(2.58*(1-np.exp(-u/.0065))+2.41*(1-np.exp(-u/.043))))
    w=np.sin(q)+.40*np.sin(2*q-.47)+.21*np.sin(3*q)+.12*np.sin(5*q)
    w=np.tanh(w*1.68)
    return w*ease(u/.00035)*np.exp(-u/decay)

def tear(texture,u,rate,seed):
    # Stretch the selected torn-paper edge. The accelerating sweep gives
    # each attack its own direction and keeps the middle from sounding static.
    src=warp(texture,.017+rate*(.85*u+.022*(1-np.exp(-u/.04))))
    src=filt(src,[290,9000])
    src/=max(1e-6,rms(src[(u>0)&(u<.15)]))
    rng=np.random.default_rng(seed)
    crack=filt(rng.normal(size=len(u)),[880,10300],order=2)
    crack+=.41*filt(rng.normal(size=len(u)),[300,1100],order=2)
    front=norm(crack)+.65*np.sin(TAU*(185*u+4.6*(1-np.exp(-u/.00112))))
    return place(timed(src,.71*np.exp(-u/.038)+.35*np.exp(-u/.146)),.56*np.sin(u*23)) + place(front*np.exp(-u/.011))

def drop(texture,anchor,n,take):
    # Three compact attacks, a heavy tank latch, and the much wider finale.
    big=take==4
    latch=take==3
    start=[3,3,3,64,6][take]/60
    t=np.arange(n)/OS-start
    u=np.maximum(t,0)
    slope=[1.0,1.08,.93,1.32,.77][take]
    root=[57,61,52,63,46.25][take]
    rng=np.random.default_rng(32000+take)
    strike=ease(t/.00026)
    prep=np.zeros((n,2))
    if not latch:
        inhale=norm(filt(warp(texture,.13-t*2.3),[240,6000]))
        cut=.048 if big else .011
        prep=timed(inhale,env(t,(-start,0),(-cut-.012,.22),(-cut,0)))
        prep+=place(np.sin(TAU*(117*t+640*t**2))*env(t,(-start,0),(-cut-.014,.35),(-cut,0)))
    # The core drops from a hard pitch bend into a sustained, centered bass.
    pulse=thump(u,root,[.128,.119,.145,.093,.26][take],slope)
    bass=place(pulse*1.52)
    # Isolate the pressure from the Luna track. Discard the original high
    # glass partials completely. A little broadband weight after the downbeat.
    floor=warp(anchor,.1+u*slope)
    bed=filt(mono(floor),[69,395])
    active=(t>0)&(t<.15)
    bed=bed/max(.00001,rms(bed[active]))
    bass+=place(.35*bed*np.exp(-u/(.28 if big else .117)))
    fracture=tear(texture,u,[1.32,1.59,1.12,1.91,.87][take],20261214+take)
    rip=place(filt(rng.normal(size=len(t)),[195,2300],order=2))
    rip=norm(rip)*np.exp(-u[:,None]/(.125 if big else .05))
    edge=(1.27*fracture+.42*rip)
    # A short burst of FM distortion is the leading edge of the synth.
    drive=phase(62+132*np.exp(-u/.022)+78*np.exp(-u/.005))
    buzz=np.sin(drive*2+.7*np.sin(drive*3.04)+3.1*np.exp(-u/.045)*np.sin(drive*4.11))
    edge+=place(.56*buzz*np.exp(-u/.036))
    pressure=(1.+.13*np.sin(TAU*u*12))*ease(u/.009)
    if big:
        pitch=46.25+87*np.exp(-u/.067)+11*np.exp(-u/.34)
        rhythm=env(u,(0,0),(.028,1),(.127,.93),(.189,.43),(.215,.87),(.366,.64),(.54,.29),(.86,.045),(1.07,0))
        roar=growl(pitch*2,rhythm,1.14+1.55*np.exp(-u/.13)+.43*np.sin(u*32),.93)
        # A low, broad open fifth blooms outwards behind the descending voice.
        fifth=growl(138.75+19*np.exp(-u/.21)-13*u,
                     ease(u/.081)*np.exp(-u/.40),.42+.32*np.cos(17*u),.73)
        roar=roar*.8+fifth*.59
        # Two faster stereo rips follow the heavy downbeat. Frames 14 & 24.
        for at,pan,tune in ((8/60,-.69,84.),(18/60,.69,45.)):
            v=np.maximum(t-at,0)
            # Make a little space before each new wave. Duck the bed and
            # let it return after the crack, keeping the three hits distinct.
            valley=ease((t-at+.042)/.031)*(1-ease(v/.032))
            roar=timed(roar,1-.73*valley)
            bass=timed(bass,1-.59*valley)
            edge=timed(edge,1-.77*valley)
            slam=thump(v,tune,.18,.43)
            bass+=place(.86*slam*ease(v/.004))
            whip=warp(texture,.154+.38*pan**2+v*(1.4+pan*.4))
            whip=filt(whip,[385,6600])
            whip/=max(1e-6,rms(whip[(v>0)&(v<.094)]))
            edge+=place(timed(whip,1.04*ease(v/.0007)*np.exp(-v/.039)),pan)
            slap=norm(filt(rng.normal(size=len(t)),[480,7300]))
            skid=TAU*(154*v+3.9*(1-np.exp(-v/.0046)))
            slap=.74*slap+.89*np.tanh(1.98*np.sin(skid+.51*np.sin(3.04*skid)))
            edge+=place(slap*ease(v/.00039)*np.exp(-v/.017),pan*.5)
        noise=norm(filt(rng.normal(size=(n,2)),[310,2280]))
        roar+=timed(noise,.21*ease(u/.034)*np.exp(-u/.28))
    else:
        dur=[.143,.116,.165,.070][take]
        pitch=(1.72*root+143*np.exp(-u/(.039/slope))+12*np.cos(37*u+.4*take))
        bend=1.10+1.35*np.exp(-u/.06)+.47*np.sin(u*40+take)
        roar=growl(pitch,pressure*np.exp(-u/dur),bend,[1.0,1.13,.86,.82][take])
        roar*=.91 if not latch else .69
    # Space opens only after the strike. Let the tail fall back behind the
    # next movement, keeping the first few milliseconds dry and intelligible.
    crest=timed(edge,.85*strike)
    synth=timed(roar,strike)
    air=smudge(crest*.53+synth,.92 if big else .32,70+take)
    air*=.27 if big else .18
    return {"gravity":timed(bass,strike), "tear":crest, "synth":synth, "space":air+prep}

def kinetic(texture, n, is_refill):
    """Drive accelerating folds and the charge with one swept bass voice."""
    t=np.arange(n)/OS
    u=np.minimum(t,1.)
    rng=np.random.default_rng(703 if is_refill else 846)
    # Curved pitch rise with a second voice going in the opposite direction.
    pitch=42.5*2**(.95*u+.88*u**3) if is_refill else 39.*2**(1.34*u+1.08*u**3)
    lobe=phase(3.6+4*u+22*u**4)
    flutter=.75+.25*np.cos(lobe)
    if is_refill:
        speed=env(t,(0,0),(.095,.08),(.205,.18),(.54,.34),(.86,.59),(.994,.87),(1.027,0))
        # Hard break immediately before the tank closes.
        speed*=1-ease((t-.999)/.021)
    else:
        speed=env(t,(0,.015),(.18,.24),(.36,.32),(.62,.58),(.84,.75),(.953,1),(.997,0))
    speed*=flutter
    turbine=phase(pitch)
    body=np.tanh(1.3*np.sin(turbine)+.55*np.sin(2*turbine-.67)+.29*np.sin(5*turbine))
    gravity=place(1.03*body*speed)
    stack=growl(pitch*2.,speed,.54+1.37*u**2+.16*np.cos(lobe))
    opposing=growl(305-232*u+.47*np.sin(t*43),speed,.67+u)
    accent=warp(texture,.71-.29*t-.38*t**3)
    air=norm(filt(accent,[510,7100]))
    hiss=place(timed(air,speed),.67*np.sin(9*t+16*t*t))
    teeth=np.zeros((n,2))
    if is_refill:
        # A double-sided synth clutch, followed by eight shortening gated
        # pulls. No glass chime, plucked tine or held high sine wave.
        for i,f in enumerate([MARKS["open"]]+MARKS["folds"]):
            k=round(f*OS/FPS)
            length=int((.16-.009*i)*OS)
            v=np.arange(length)/OS
            base=74+7.6*i
            p=TAU*(base*v+1.95*(1-np.exp(-v/.005)))
            z=np.tanh(2.5*np.sin(p+.87*np.sin(2.04*p))+.64*np.sin(p*3))
            noise=norm(filt(rng.normal(size=len(v)),[310,4200]))
            snap=(.78*z+.44*noise)*ease(v/.00047)*np.exp(-v/(.027-i*.00145))
            punch=thump(v,59+3*i,.039,.55)
            teeth[k:k+length]+=place(snap*(1.02 if not i else .48+i*.033),-.49*(-1)**i)
            gravity[k:k+length]+=place(punch*(1.07 if not i else .38+i*.025))
        teeth*= (1-ease((t-.999)/.02))[:,None]
        gravity*=(1-ease((t-.999)/.02))[:,None]
    else:
        # The final upward surge drops away to a narrow silent gap in Finale.
        high=phase(246+382*u**2+629*u**8)
        jet=np.tanh(1.9*np.sin(high+1.87*np.sin(.503*high)+1.55*np.sin(.255*high)))
        teeth=place(.26*jet*speed*u**2,.45*np.cos(t*18))
    return {"gravity":gravity,"synth":.74*stack+.38*opposing,"tear":teeth,
            "space":.32*hiss}

def recover(texture,n):
    t=np.arange(n)/OS
    env0=ease(t/.007)*np.exp(-t/.152)*(1-ease((t-.42)/.15))
    freq=34+194*np.exp(-t/.101)
    body=np.tanh(np.sin(phase(freq))*1.31)
    rasp=warp(texture,.09+.89*t-.58*t*t)
    spray=norm(filt(rasp,[247,5100]))
    return {"synth":growl(freq*2,env0,.41+1.42*np.exp(-t/.071)),
            "gravity":place(body*env0),"space":.36*timed(spray,env0)}

def read(path):
    x,rate=sf.read(path,always_2d=True)
    return signal.resample_poly(x,OS,rate,axis=0)

def render(parts,role):
    # Mid/side split before the drive stage. Bass stays in the center.
    x=sum(parts.values())
    center=x.mean(axis=1)
    side=filt((x[:,1]-x[:,0])/2,167,"highpass")
    x=place(center)+np.stack([-side,side],axis=1)
    # Drive the dense part without flattening the dry crack. Oversample
    # the nonlinear sections and filter while coming back to 48 kHz.
    mid=filt(x,[142,2640],order=2)
    x=x+.33*np.tanh(1.56*mid)
    x=1.96*np.tanh(x/1.96)+.093*x
    x=filt(x,28,"highpass")
    x=filt(x,13400,"lowpass",order=5)
    y=signal.resample_poly(x,1,2,axis=0)
    n=np.arange(len(y))/SR
    fade={"charge":.019,"finale":.16,"reload":.06,"recover":.093}.get(role,.085)
    y=timed(y,ease(n/.003)*ease(n[::-1]/fade))
    y*=gain(LOUD[role]-loudness(y))
    # Brief linked gain reduction only near exceptional transients.
    maxim=ndimage.maximum_filter1d(np.abs(y).max(1),int(.0065*SR),mode="nearest")
    gain_curve=np.minimum(1.,gain(PEAK_CEILING-.24)/np.maximum(1e-8,maxim))
    y=timed(y,ndimage.gaussian_filter1d(gain_curve,SR*.00086))
    y*=min(1.0,gain(PEAK_CEILING)/peak(y))
    # Remove residual DC ahead of quantization without a boundary click.
    window=ease(n/.01)*ease(n[::-1]/.012)
    y-=window[:,None]*(y.sum(axis=0)/window.sum())
    return y

def build(root,dest,stems):
    a=dest/"audio"
    a.mkdir(exist_ok=True,parents=True)
    texture,anchor=read(root/"eleven"/"04.mp3"),read(root/"luna_b"/"04.wav")
    report={"pick":"04 Rift Tear EX","rate":SR,"channels":2,"fps":FPS,
            "cues":{},"sequence_start_samples":{}}
    clips={}
    for i,(role,(name,frames,release)) in enumerate(CLIPS.items()):
        n=frames*OS//FPS
        if i<3 or role=="finale":
            parts=drop(texture,anchor,n,4 if role=="finale" else i)
        elif role=="reload":
            parts=kinetic(texture,n,True)
            close=drop(texture,anchor,n,3)
            parts={k:.61*v+.98*close[k] for k,v in parts.items()}
        elif role=="charge":
            parts=kinetic(texture,n,False)
        else:
            parts=recover(texture,n)
        if stems:
            folder=dest/"Stems"/role
            folder.mkdir(exist_ok=True,parents=True)
            for k,v in parts.items():
                # These are pre-master parts, padded down together by 24 dB.
                sf.write(folder/(k+".wav"),signal.resample_poly(v,1,2,axis=0)/16,SR,subtype="FLOAT")
        path=a/(role+".wav")
        mix=render(parts,role)
        sf.write(path,np.rint(mix*32767).astype("<i2"),SR,subtype="PCM_16")
        x,rate=sf.read(path,always_2d=True)
        if rate!=SR or x.shape!=(frames*800,2) or x[[0,-1]].any():
            raise ValueError("Wrong clip shape or endpoints for "+role)
        stat=dict(action=name,frames=frames,samples=len(x),release_frame=release,
                  release_sample=None if release is None else release*800,
                  estimated_peak_dbtp=round(db(peak(x)),3),rms_dbfs=round(db(rms(x)),3),
                  estimated_lufs=round(float(loudness(x)),3),
                  sha256=hashlib.sha256(path.read_bytes()).hexdigest())
        if role=="reload":
            stat.update(markers=MARKS,seal_sample=800*MARKS["seal"])
        if role=="finale":
            stat.update(wave_frames=[6,14,24])
        report["cues"][role]=stat
        print(role,len(x),stat["estimated_peak_dbtp"],stat["rms_dbfs"],stat["estimated_lufs"])
        clips[role]=x
    reel=[]
    for key,pause in [("burst_1",.09),("burst_2",.115),("burst_3",.115),("reload",.16),
                      ("charge",.195),("finale",0),("charge",.33),("recover",0)]:
        reel.append(np.zeros((round(pause*SR),2)))
        tag="charge_again" if key in report["sequence_start_samples"] else key
        report["sequence_start_samples"][tag]=sum(len(r) for r in reel)
        reel.append(clips[key])
    sf.write(dest/"Rift Tear EX - Full sequence.wav",np.concatenate(reel),SR,subtype="PCM_16")
    sf.write(dest/"Rift Tear EX - Finale.wav",np.concatenate([clips["charge"],clips["finale"]]),SR,subtype="PCM_16")
    (dest/"cues.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("root",type=Path)
    p.add_argument("dest",type=Path)
    p.add_argument("--stems",action="store_true")
    args=p.parse_args()
    build(args.root,args.dest,args.stems)
