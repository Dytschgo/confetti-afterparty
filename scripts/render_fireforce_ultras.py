"""Wave 22 / Round 3. Offline stereo foley mix on the approved Round 2 PCM.
Run python render_fireforce.py with numpy, scipy, soundfile and ffmpeg.
Use --out <folder> for an isolated listening pass. Never write to the source.
"""
from pathlib import Path
from functools import lru_cache
import argparse, json, subprocess
import numpy as np
import scipy.signal as sig
import soundfile as sf

HERE=Path(__file__).resolve().parent
OUT=HERE
BASE=HERE/'r2_backup'
FOLEY=HERE/'foley_r3'
PLAN=json.loads((HERE.parent/'astra_ns_sound_plan.json').read_text(encoding='utf8'))['ultras']
FS=44100
TAU=2*np.pi
N=lambda t: round(t*FS)
ns=lambda n: round(n*FS/1_000_000_000)
rms=lambda x: np.sqrt(np.mean(x*x))
db=lambda x: 20*np.log10(max(1e-15,x))
amp=lambda x: 10**(x/20)
def ramp(x):
    return .5-.5*np.cos(np.pi*np.clip(x,0,1))
def band(x,lo,hi):
    for f,kind in ((lo,'highpass'),(hi,'lowpass')):
        x=sig.sosfilt(sig.butter(5,f,btype=kind,fs=FS,output='sos'),x,axis=0)
    return x

@lru_cache(None)
def source(name):
    a,s=sf.read(FOLEY/(name+'.wav'))
    assert s==FS and a.shape[1]==2
    return a

def loud(x):
    # Linked RMS of the loudest 90 ms. Prevent ice and spark peaks from
    # determining the level of an entire take.
    n=min(len(x),N(.09))
    p=np.r_[0,np.cumsum((x*x).mean(axis=1))]
    return np.sqrt((p[n:]-p[:-n]).max()/n)

def foley(u,x):
    out=np.zeros_like(x)
    key=u['id']
    k=u['climax_ns']/1e9
    def times(role):
        return [e['t_start_ns']/1e9 for e in u['events'] if e['role'].startswith(role)]
    def lay(name,at,d,level,rate=1,offset=0,lo=65,hi=2900,pan=0,
            attack=.012,release=.07,gain=1,echo=0):
        t=np.arange(N(d))/FS
        value=lambda v: v(t) if callable(v) else v
        pos=offset*FS+np.cumsum(np.broadcast_to(value(rate),t.shape))
        pos-=pos[0]-offset*FS
        raw=source(name)
        index=np.arange(len(raw))
        y=np.column_stack([np.interp(pos,index,c,left=0,right=0) for c in raw.T])
        y=band(y,lo,hi)
        y/=max(1.e-8,loud(y))
        if name in ('fire','glacier','gears_slow','steel','arc'):
            y=2.95*np.tanh(y/2.95)
        if name=='fire' and lo>=250:
            # Bring out small sparks between the loud wood pops.
            y=1.25*np.tanh(y*1.27)
        if name=='glacier' and key=='prism_ricochet':
            # Excite the low, inharmonic body of the crystal from the
            # recorded fracture itself. No separate, repeated impacts.
            body=np.zeros_like(y)
            for hz,q in ((108,17),(169,31),(258,39),(367,44)):
                b,a=sig.iirpeak(hz,q,fs=FS)
                body+=sig.lfilter(b,a,y,axis=0)
            y=.83*y+.58*body/max(1e-8,loud(body))
        shape=amp(level)*ramp(t/attack)*ramp((t[-1]-t)/release)*value(gain)
        angle=(1+np.clip(value(pan),-.98,.98))*np.pi/4
        # Preserve native stereo and move the balance through the crossing.
        y=np.column_stack((y[:,0]*np.cos(angle),y[:,1]*np.sin(angle)))
        y*=(shape*np.sqrt(2))[:,None]
        def place(z,delay):
            start=N(at+delay)
            n=min(len(z),len(out)-start)
            if n>0: out[start:start+n]+=z[:n]
        place(y,0)
        if echo:
            tail=band(y,125,1510)
            for dt,level in ((.136,1),(.297,.65),(.457,.38)):
                place(tail[:,::-1]*echo*level,dt)
    def fly(t):
        return np.tanh((t-.42)/.079)
    if key=='phantom_express':
        lay('gale',0,5.12,-31,.79,.22,115,1900,lambda t:.57*np.sin(3.8*t))
        lay('horn',.05,1.90,-21.7,.86,0,94,2280,-.12,.018,.21,echo=.23)
        lay('rail',1.56,3.48,-26.5,.97,.34,95,2030,
            lambda t:.32*np.sin(4.93*t),.33,.63)
        lay('steam',1.66,1.34,-27,1.09,.02,290,3100,.49,.036,.39)
        for i in range(3):
            a=times(f'train {i+1} engine')[0]
            lay('rail',a-.42,.97,-21+i,lambda t:1.15-.48*fly(t),
                [.97,1.61,2.18][i],105,2650,lambda t:.92*fly(t),.21,.29,
                lambda t:1/(1+((t-.42)/.24)**2)**.65)
            lay('steam',a-.24,.62,-30+i,1.29,.52+i*.43,420,2940,
                lambda t:.77*np.tanh((t-.24)/.08),.21,.31)
        lay('horn',4.4,.75,-22.6,lambda t:.97-.23*ramp((t-.13)/.47),.07,110,1660,
            lambda t:.49-.95*ramp(t/.65),.055,.099,echo=.16)
        lay('steam',5.60,1.50,-19.5,1.17,.01,181,3130,
            lambda t:.37*np.cos(4*t),.022,.38,lambda t:1+.65*ramp(t/.49))
        lay('steam',5.72,1.38,-24.5,.60,.59,530,3080,-.24,.16,.29)
    elif key=='typhoon_drones':
        lay('gale',0,5.36,-22.5,.88,.19,70,2900,
            lambda t:.81*np.sin(3.48*t+.47*t*t),.15,.13,lambda t:1+.46*ramp((t-2.7)/1.21))
        lay('gale',2.74,2.62,-24,.61,.39,100,2150,lambda t:-.66*np.sin(6.2*t),.44,.12)
        for i,a in enumerate(times('beam pulse')[:3]):
            lay('whip',a-.081,.43,-23+i,.69+.08*i,0,105,2750,
                lambda t:.94*np.tanh((t-.08)/.032),.018,.17)
            lay('gale',a-.42,.88,-26+i,lambda t:1.22-.49*fly(t),1.03,
                210,3060,lambda t:.86*fly(t),.39,.39)
        lay('gale',k,1.61,-17.5,1.08,.93,74,3050,lambda t:.86*np.sin(8*t),.096,.45)
        lay('whip',k+.47,1,-19,.54,0,75,2800,lambda t:.8*np.cos(5*t),.025,.23)
    elif key=='annihilator':
        lay('thunder',0,2.74,-17.5,.86,.014,38,2220,-.13,.021,.09)
        lay('gale',0,2.73,-27,1.23,.24,240,2590,lambda t:.72*np.sin(5.12*t),.29,.09)
        lay('arc',k,2.54,-25,.55,.42,222,2670,
            lambda t:.41*np.sin(9*t),.043,.14,lambda t:.83+.17*np.cos(t*8))
        lay('thunder',k+1.98,1.86,-21.5,.83,1.72,44,1510,.29,.16,.53)
    elif key=='chrono_singularity':
        lay('gears_slow',0,1.91,-19.3,.64,.54,85,2370,-.19,.013,.067,echo=.12)
        lay('gears_slow',.06,1.84,-24,.52,3.16,68,1470,.42,.065,.08)
        lay('gale',2.10,3.32,-24.5,.49,.36,83,1370,
            lambda t:.61*np.sin(2.1*t),.48,.19,echo=.22)
    elif key=='solar_guillotine':
        lay('fire',0,3.39,-20,.79,.08,106,3110,-.19,.093,.077,
            lambda t:1+.91*ramp((t-1.12)/1.49))
        lay('fire',1.63,1.77,-22,.96,.03,122,2710,.38,.064,.08)
        # Slow the bright sparks into the audible midrange and stagger
        # the hearth crackles so the twelve contacts have a continuous bed.
        lay('fire',.28,3.11,-26,.52,1.13,410,2980,.27,.31,.13)
        lay('fire',.62,2.76,-28,.67,2.08,346,3040,-.55,.19,.11)
        for i,a in enumerate(times('sword contact')):
            side=(-1)**i*.62
            lay('steel',a-.104,.35,-32+.35*i,.51+.037*(i%5),.14+.115*i,
                165,2550,side,.089,.18)
            lay('fire',a-.105,.34,-34+.51*i,1.35,.06+.09*(i%4),
                107,2900,-side,.10,.18)
        lay('steel',k,1.47,-24,.48,1.19,96,2420,.23,.012,.25)
        lay('fire',k,3.15,-16.5,.88,.23,102,2850,-.21,.047,.49)
        lay('fire',k+.38,2.64,-22,.63,.14,157,2650,.36,.12,.68)
        lay('fire',4.2,2.5,-26,.63,1.68,445,3090,.32,.17,.34,
            lambda t:1+.63*ramp(t/2.44))
        lay('fire',4.39,2.32,-28,.53,2.67,260,3000,-.47,.225,.34)
        lay('steam',4.35,2.29,-33,.41,1.19,810,2680,-.11,.47,.58)
        lay('glacier',k+.09,.91,-27,.53,.02,72,1250,.41,.028,.29)
    elif key=='prism_ricochet':
        legs=times('laser leg')
        lay('arc',legs[0]-.51,3.19,-27.5,.62,.37,190,2840,
            lambda t:.69*np.sin(t*12.3),.54,.11)
        # One continuous arc plus grouped pressure sweeps, never forty ticks.
        for i,a in enumerate(legs[::8]):
            side=(-1)**i
            lay('whip',a-.06,.61,-29+.76*i,.73+.06*i,0,120,2410,
                lambda t:side*.88*np.cos(t*7.17),.038,.14)
        lay('glacier',k,2.02,-18.5,.49,0,67,2370,-.18,.004,.31)
        lay('glacier',k+.63,1.28,-23.5,.66,1.55,91,2670,.58,.084,.24)
    else:
        raise ValueError(key)
    for w in u['vacuum_windows']:
        b=ns(w['start_ns'])
        a=ns(w['start_ns']-w['choke_lead_ns'])
        out[a:b]*=ramp(np.linspace(1,0,b-a))[:,None]
        out[b:ns(w['impact_ns'])]=0
    out[-N(.085):]*=ramp(np.linspace(1,0,N(.085)))[:,None]
    return out
def master(x,u,j):
    k=ns(u['climax_ns'])
    end=ns(u['vacuum_windows'][-1]['start_ns'])
    mix=x+foley(u,x)
    pre=mix[:k]
    strike=rms(mix[k:k+N(.25)])
    # Keep the approved build level and reserve margin for the final swell.
    pre*=min(1,amp(.25)*rms(x[:k])/rms(pre))
    loudest=max(rms(pre[end-N(d):end]) for d in (1,.25))
    trim=min(1,strike/amp(10.85)/loudest)
    pre*=(1-(1-trim)*ramp((np.arange(k)-end+N(1.38))/N(.38)))[:,None]
    mix*=amp(-17.02)/rms(mix)
    # Smooth peak shoulder only on excursions. No change below -3 dBFS.
    shoulder=amp(-3)
    for _ in range(3):
        p=tp(mix)
        if p<=amp(-1.67): break
        ceiling=amp(-1.74)
        head=ceiling-shoulder
        over=np.abs(mix)>shoulder
        v=mix[over]
        mix[over]=np.sign(v)*(shoulder+head*np.tanh((abs(v)-shoulder)/head))
        mix*=amp(-17.02)/rms(mix)
    mix*=amp(-1.76)/tp(mix)
    rng=np.random.default_rng(22300+j)
    q=np.rint(mix*32768+(rng.random(mix.shape)-rng.random(mix.shape))*(mix!=0)).astype(np.int16)
    for w in u['vacuum_windows']:
        q[ns(w['start_ns']):ns(w['impact_ns'])]=0
    return q

def tp(x):
    return abs(sig.resample_poly(x,4,1,axis=0,window=('kaiser',9.0))).max()

def bands(x):
    p=(abs(np.fft.rfft(x,axis=0))**2).sum(axis=1)
    f=np.fft.rfftfreq(len(x),1/FS)
    return 100*np.histogram(f,[0,120,1200,3200,6500,FS/2],weights=p)[0]/p.sum()

def transients(x,u):
    # Slide 2.5 to 25 ms windows in 1 ms steps. A dry transient must
    # stand above BOTH neighbouring 40 ms intervals by at least 10 dB.
    # The mandated clock vacuum and its attack split the analysis in two.
    power=np.r_[0,np.cumsum((x*x).mean(axis=1))]
    def level(a,b):
        return 10*np.log10(np.maximum(1e-15,(power[b]-power[a])/(b-a)))
    worst=-np.inf; count=0; crest=0
    start=N(.5)
    for w in u['vacuum_windows']:
        end=min(ns(w['start_ns']),ns(u['climax_ns'])-N(.3))
        segment=x[start:end]
        crest=max(crest,db(abs(segment).max()/rms(segment)))
        margin=N(.040)
        for dur in (.0025,.005,.01,.015,.020,.025):
            n=N(dur)
            a=np.arange(start+margin,end-margin-n+1,N(.001)); b=a+n
            delta=level(a,b)-np.maximum(level(a-margin,a),level(b,b+margin))
            worst=max(worst,delta.max())
            count+=np.count_nonzero(delta>=10)
        start=ns(w['impact_ns'])
    return crest,worst,count

def audit(u):
    path=OUT/('ultra_'+u['id']+'.wav')
    x,fs=sf.read(path)
    assert fs==FS and x.shape==(ns(u['duration_ns']),2) and sf.info(path).subtype=='PCM_16'
    k=ns(u['climax_ns'])
    pre=x[:k]; drop=x[k:k+N(.25)]
    start=ns(u['vacuum_windows'][-1]['start_ns'])
    silence=[]
    for w in u['vacuum_windows']:
        a,b,c=[ns(w[key]) for key in ['start_ns','end_ns','impact_ns']]
        silence.append((a,b,c,np.count_nonzero(x[a:c]),abs(x[c]).max()))
    p=db(tp(x)); r=db(rms(x)); peak=db(abs(x).max()); crest=peak-r
    before=db(rms(pre)); strike=db(rms(drop)); jump=strike-before
    shrill=bands(drop)[3]
    print(u['id'],len(x),'pre/climax/jump',np.round([before,strike,jump],3),'RMS/TP/crest',np.round([r,p,crest],3))
    print('zero windows, guards & attack',silence)
    print('drop bands',bands(drop).round(2),'full',bands(x).round(2),
          'jump vs active last 1s / last 250ms / prior 250ms',
          np.round([strike-db(rms(x[start-N(1):start])),strike-db(rms(x[start-N(.25):start])),strike-db(rms(x[k-N(.25):k]))],2))
    # Spectrogram audit with 75% overlap. Report median sub/mid/air by segment.
    f,t,z=sig.stft(x.T,fs=FS,nperseg=2048,noverlap=1536)
    z=(abs(z)**2).sum(axis=0)
    spectrum=np.array([z[(f>=a)&(f<b)].sum(axis=0) for a,b in [(0,120),(120,1200),(1200,3200),(3200,6500)]])
    print('STFT median dB, columns build/hit/tail',np.round(np.stack([10*np.log10(np.median(spectrum[:,sl],axis=1)+1e-14)
          for sl in [t<start/FS,(t>=k/FS)&(t<k/FS+.25),t>k/FS+.25]],axis=1),1).tolist())
    print('100ms RMS',np.round([db(rms(y)) for y in np.split(x,len(x)//4410)]).astype(int))
    cf,excess,count=transients(x,u)
    active=[strike-db(rms(x[start-N(d):start])) for d in (1,.25)]
    print('build crest / worst local excess / isolated windows',round(cf,2),round(excess,2),count)
    print('RESULT',u['id'],k,*np.round([r,p,jump,*active,bands(x)[3],shrill,cf,excess],4),count)
    ok=(min(jump,*active)>=10.5 and -17.3<=r<=-16.8 and -2<=p<=-1.5 and count==0 and
        shrill<=1.2 and bands(x)[3]<=1.2 and all(not a[3] and a[4]>0 for a in silence))
    print('PASS' if ok else 'ADJUST')
    return ok

def render(j,u):
    name='ultra_'+u['id']+'.wav'
    x,sr=sf.read(BASE/name)
    assert sr==FS and x.shape==(ns(u['duration_ns']),2)
    assert ns(u['climax_ns'])==u['climax_frame']*1470
    y=master(x,u,j)
    sf.write(OUT/name,y,FS,subtype='PCM_16')
    return audit(u)

def showcase():
    clips=[]
    for u in PLAN:
        if clips: clips.append(np.zeros((N(.70),2),dtype=np.int16))
        clips.append(sf.read(OUT/('ultra_'+u['id']+'.wav'),dtype='int16')[0])
    x=np.vstack(clips)
    subprocess.run(['ffmpeg','-v','error','-y','-f','s16le','-ar',str(FS),'-ac','2','-i','pipe:0',
                    '-c:a','libmp3lame','-b:a','192k','-ar',str(FS),'-ac','2','showcase_fireforce_r3.mp3'],
                   input=x.tobytes(),cwd=OUT,check=True)
    y,s=sf.read(OUT/'showcase_fireforce_r3.mp3')
    assert s==FS and y.shape==x.shape
    print('Showcase',len(y)/s,'s, decoded TP',round(db(tp(y)),3))
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--out',type=Path,default=HERE)
    OUT=parser.parse_args().out.resolve()
    if OUT.is_relative_to(BASE) or OUT.is_relative_to(FOLEY):
        raise SystemExit('Refusing to write inside source directories')
    OUT.mkdir(parents=True,exist_ok=True)
    passed=[render(j,u) for j,u in enumerate(PLAN)]
    if not all(passed): raise SystemExit('Mix audit failed')
    showcase()





