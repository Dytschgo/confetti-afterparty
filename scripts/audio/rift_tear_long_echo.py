"""Rift Tear EX / Long Echo. Add the decaying synth answers to the EX bank.

Run rift_tear_ex.py with --stems, then this script with its output as source.
The 60 fps action lengths never change. Each WAV includes its own stereo decay.
"""
import argparse
from pathlib import Path
import json
import hashlib
import numpy as np
import soundfile as sf
from scipy import signal
from rift_tear_ex import SR, OS, TAU, gain, db, rms, norm, mono, filt, place, timed, env, ease, growl, phase, peak, loudness

# 60 fps audio extents including tails, independent of the skeletally animated span.
DURATION = {"burst_1":116,"burst_2":111,"burst_3":123,"reload":174,
            "charge":60,"finale":336,"recover":124}
def bpf(x,lo,hi):
    return filt(x,[lo,hi],rate=SR,order=2)

def level_to(x,target):
    return x * gain(target)/max(1.e-8,rms(x))

def slew(x,times):
    return np.column_stack([np.interp(times*SR,np.arange(len(ch)),ch,left=0,right=0) for ch in x.T])

def place_at(output, sample, src):
    k=min(len(src),len(output)-sample)
    if k>0:
        output[sample:sample+k]+=src[:k]

def call(voice,kind,pitch,duration,curve):
    # Dense saw choir travelling down a fifth, then down an octave.
    # Pitch and oscillator phase diverge as the sound opens into the sides.
    t=np.arange(round(OS*duration))/OS
    wide=kind=="finale"
    f=98.*pitch*(1+.77*np.exp(-t/.060)+.26*np.exp(-t/.24)-.215*t/duration)
    f*=1+.038*np.sin(t*26)*np.sin(t/duration*np.pi)
    envelope=ease(t/.009)*np.exp(-t/(.245 if wide else .157))*(1-ease((t/duration-.62)/.38))
    edge=1.44-.56*np.sin(TAU*t*2.4)+.38*np.sin(17*t+curve)
    x=growl(f,envelope,edge,.81)
    x+=.67*growl(f*1.497,envelope,.38+1.03*np.exp(-t/.26),.77)
    q=phase(f)
    # An octave copy reaches small speakers and gives the echo its vowel.
    vowel=np.tanh(1.72*np.sin(2*q+1.35*np.sin(q)+.60*np.cos(4.03*q)))
    x+=place(.61*vowel*envelope,.43*np.sin(12*t))
    y=signal.resample_poly(x,1,2,axis=0)
    # Catch the original moving texture just behind the first impact.
    v=np.arange(len(y))/SR
    sliver=slew(voice,.013+v*.83)
    sliver=bpf(sliver,106,4700)
    sliver=timed(sliver,ease(v/.012)*(1-ease((v/duration-.61)/.34)))
    return norm(y)+.66*norm(sliver)

def distance(x,seed,span):
    # Independent reflections after a shared 32 ms front. No pure sustained
    # high partials. The late field retains the descending pitch of the source.
    rng=np.random.default_rng(seed)
    t=np.arange(round(SR*span))/SR
    h=np.stack([rng.normal(size=len(t)),rng.normal(size=len(t))],axis=1)
    h=timed(h,ease((t-.032)/.104)*np.exp(-t*4.85/span))
    h/=np.linalg.norm(h,axis=0)
    y=signal.fftconvolve(bpf(x,144,2800),h,axes=0)[:len(x)]
    return y

def design(src,key,raw,start,index):
    if key=="charge":
        return raw,np.zeros_like(raw),[]
    big=key=="finale"
    refill=key=="reload"
    finish=key=="recover"
    n=DURATION[key]*800
    k=round(SR*start)
    x=np.zeros((n,2))
    direct=x.copy()
    direct[:len(raw)]=raw
    voice=sf.read(src/"Stems"/key/"synth.wav",always_2d=True)[0][k:]
    # Delays are measured from the optical contact. The three waves in the
    # finale have room to pass before the long left/right responses begin.
    if big:
        tempo=1.
        length=.64
        attacks=[(.081,-.66,7,-25),(.202,.62,0,-24),(.426,-.76,0,-17),
                 (.682,.78,-5,-18.6),(.956,-.57,-12,-19.8),(1.257,.70,0,-21.7),
                 (1.588,-.81,-5,-23.5),(1.971,.66,-12,-25.4),(2.421,-.53,-5,-27.6),
                 (2.921,.76,-12,-30.8),(3.506,-.63,-17,-34.1),(4.132,.37,-12,-38.1)]
        body=1.
    elif refill:
        tempo=1.
        length=.373
        attacks=[(.09,-.58,0,-22.9),(.215,.69,-5,-20.4),(.389,-.77,-12,-22.1),
                 (.605,.62,-5,-25.3),(.865,-.68,-12,-28.8),(1.173,.49,-12,-34.9)]
        body=1.13
    elif finish:
        tempo=1.
        length=.44
        attacks=[(.12,.47,-5,-28),(.345,-.57,-12,-28.1),(.647,.66,-12,-31.1),
                 (1.018,-.51,-17,-35.2),(1.399,.24,-12,-41.)]
        body=.87
    else:
        length=.357
        tempo=[1.,.935,1.08][index]
        attacks=[(.103,.56,0,-24.6),(.222,-.69,0,-21.7),(.393,.73,-5,-23.1),
                 (.60,-.57,-12,-25.8),(.84,.61,-5,-29.4),(1.124,-.50,-12,-33.3),
                 (1.423,.26,-17,-37.3)]
        body=[1.,1.082,.941][index]
    original=call(voice,key,body,length,index*.91)
    # Stack the energy above mono bass to form a wide, unmistakably synthetic
    # answer. Small speed curves keep every reflection from being a straight copy.
    records=[]
    for j,(offset,pan,step,level) in enumerate(attacks):
        speed=2**(step/12)
        at=k+round(SR*tempo*offset)
        dt=np.arange(round(length*SR*min(1.6,1./speed)))/SR
        wobble=.012*np.sin(dt*19+j)*dt
        read=speed*(dt-.082*dt**2/length+wobble)
        sample=slew(original,read)
        dry=mono(sample)
        sample=.68*place(dry)+.32*sample
        cut=max(1250,5250*.868**j)
        sample=bpf(sample,86 if big else 115,cut)
        # Let the low octave hit in the middle even when the texture flies wide.
        weight=mono(sample)
        low=bpf(weight,46,137)
        # Fold the low-octave replies up into a second, overdriven voice.
        # This keeps the distant returns distinct on small speakers.
        rasp=bpf(np.tanh(1.65*weight+.31)-.27*weight,268,2140)
        sample=place(low*.36)+place(sample+place(rasp*(.45 if step>-10 else .97)),
                                    np.clip(1.21*pan*np.cos(2.4*dt),-.94,.94))
        sample=timed(sample,ease(dt/.004)*np.exp(-dt/(.50 if big else .27))*(1-ease((dt/dt[-1]-.62)/.38)))
        # Control attack loudness, leaving natural pauses between echoes.
        sample*=gain(level+min(1.6,offset*.93))/max(1e-9,rms(sample[:round(.084*SR)]))
        place_at(x,at,sample)
        records.append(dict(sample=at,semitones=step,pan=pan))
    if big:
        # One long, slowly diving roar behind the stereo calls. Gate it
        # rhythmically so that the shrinking answers remain easy to hear.
        t=np.arange(3*OS)/OS
        freq=49*(1+.38*np.exp(-t/.27)-.08*t)
        mod=phase(3.81-.62*t)
        fall=ease(t/.043)*(1-ease((t-1.52)/1.37))*np.exp(-t/1.52)
        fall*=.56+.44*ease(.50+.50*np.cos(mod))
        drone=growl(freq*2,fall,.87+.45*np.sin(1.2*mod))
        drone+=place(1.28*np.tanh(1.31*np.sin(phase(freq)))*fall)
        drone=signal.resample_poly(drone,1,2,axis=0)
        place_at(x,k+round(.378*SR),level_to(drone,-28.0))
    diffuse=distance(x,448+index,1.98 if big else 1.06)
    x+=diffuse*(.49 if big else .37)
    t=np.arange(n)/SR
    x=timed(x,ease(t/.004)*ease(t[::-1]/(.55 if big else .24)))
    # Sit the side channel above the low end. Centers stay coherent in mono.
    m=mono(x)
    side_filter=signal.butter(2,[110,8800],btype="bandpass",fs=SR,output="sos")
    s=1.22*signal.sosfiltfilt(side_filter,(x[:,1]-x[:,0])*.5)
    x=place(m)+np.column_stack([-s,s])
    x=timed(x,ease(t/.002)*ease(t[::-1]/.008))
    window=ease(t/.01)*ease(t[::-1]/.012)
    x-=window[:,None]*(x.sum(axis=0)/window.sum())
    combined=direct+x
    y=combined*min(1.,gain(-3.2)/peak(combined))
    return y,x,records

def write(p,x):
    sf.write(p,np.rint(x*32767).astype("<i2"),SR,subtype="PCM_16")
    return sf.read(p,always_2d=True)[0]

def build(src,dest):
    info=json.loads((src/"cues.json").read_text())
    info["pick"]="04 Rift Tear EX / Long Echo"
    info.pop("sequence_start_samples",None)
    dest.mkdir(exist_ok=True,parents=True)
    (dest/"audio").mkdir(exist_ok=True)
    (dest/"Stems").mkdir(exist_ok=True)
    wav={}
    for index,(key,cue) in enumerate(info["cues"].items()):
        start=(cue["release_frame"] or cue.get("markers",{}).get("seal",0))/60
        raw=sf.read(src/"audio"/(key+".wav"),always_2d=True)[0]
        audio,wet,taps=design(src,key,raw,start,index)
        path=dest/"audio"/(key+".wav")
        x=write(path,audio)
        if taps:
            sf.write(dest/"Stems"/(key+"_echo.wav"),wet,SR,subtype="FLOAT")
        cue.update(samples=len(x),audio_frames=DURATION[key],echoes=taps,
                   rms_dbfs=round(db(rms(x)),3),estimated_peak_dbtp=round(db(peak(x)),3),
                   estimated_lufs=round(float(loudness(x)),3),
                   sha256=hashlib.sha256(path.read_bytes()).hexdigest())
        if x[[0,-1]].any() or len(x)!=DURATION[key]*800:
            raise ValueError(key)
        wav[key]=x
        print(key,len(x),cue["estimated_peak_dbtp"],cue["estimated_lufs"],"mono",round(db(rms(mono(x))/rms(x)),1))
    # All sequences start in sync with a 60 Hz clock and leave the tails free.
    clips=[(0,"burst_1"),(38,"burst_2"),(76,"burst_3"),(135,"reload"),
           (300,"charge"),(360,"finale"),(696,"charge"),(756,"recover")]
    info["reel"]=[dict(at=f,key=k) for f,k in clips]
    seq=np.zeros((max(t+DURATION[key] for t,key in clips)*800,2))
    for t,key in clips:
        place_at(seq,t*800,wav[key])
    info["reel_gain"]=min(1.,gain(-3.2)/peak(seq))
    write(dest/"Long Echo - Full sequence.wav",seq*info["reel_gain"])
    write(dest/"Long Echo - Finale.wav",np.concatenate([wav["charge"],wav["finale"]]))
    (dest/"cues.json").write_text(json.dumps(info,ensure_ascii=False,indent=2)+"\n",encoding="utf8")

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("src",type=Path)
    parser.add_argument("dest",type=Path)
    args=parser.parse_args()
    build(args.src,args.dest)
