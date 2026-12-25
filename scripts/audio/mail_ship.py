"""Return to Confetti. Original sample-free design, mono 24 kHz, 16-bit PCM.
numpy, scipy only. No model, recording, library samples, lyrics or dialogue."""
import os
for k in ('OPENBLAS_NUM_THREADS','OMP_NUM_THREADS','MKL_NUM_THREADS'):os.environ[k]='1'
import numpy as np
from scipy import signal
import math,wave,json
from pathlib import Path
OUT=Path(__file__).resolve().parents[2] / "assets" / "audio" / "mail"
RATE=24000
rng=np.random.default_rng(23107)
def time(seconds):return np.arange(round(seconds*RATE))/RATE
def ramp(x):
    x=np.clip(x,0,1)
    return (3-2*x)*x*x
def env(t,r,f,d):
    return ramp(t/r)*ramp((d-t)/f)
def phase(hz):return np.cumsum(np.broadcast_to(hz,np.shape(hz)))*2*np.pi/RATE
def air(t,lo,hi):
    x=signal.sosfilt(signal.butter(2,[lo,hi],fs=RATE,btype='bandpass',output='sos'),rng.normal(size=len(t)))
    return x/np.sqrt(np.mean(x*x))
def dab(x,at,y):
    i=round(at*RATE)
    n=min(len(y),len(x)-i)
    x[i:i+n]+=y[:n]
def tap(pitch,ring):
    t=time(.19)
    x=sum(amp*np.exp(-t*(29+i*19))*np.sin(2*np.pi*pitch*h*t) for i,(amp,h) in enumerate([(1,1),(.64,2.18),(.37,3.45),(.22,5.25)]))
    return env(t,.0015,.05,.19)*(x*ring+air(t,450,3650)*np.exp(-t*90)*.48)
def horn(pitch,d):
    # Lip pressure climbs through the first syllable. Fifth pipe bends a little less.
    t=time(d)
    bend=1-.088*np.exp(-31*t)-.050*ramp((t-d+.19)/.19)+.0035*np.sin(2*np.pi*4.8*t)
    x=np.zeros_like(t)
    breath=air(t,820,3900)
    for freq,g,colour in [(pitch,.70,1),(pitch*1.501,.30,.92)]:
        ph=phase(freq*(1+(bend-1)*colour))
        body=np.sin(ph)+.53*np.sin(2*ph+.21)+.29*np.sin(3*ph-.88)+.12*np.sin(4*ph)+.045*np.sin(6*ph)
        x+=g*body*(1+.035*np.sin(37*t))
    return x*env(t,.044,.165,d)+.038*breath*env(t,.014,.22,d)
def castoff():
    t=time(5.05)
    # Unlatch, answer with a smaller squeaking pipe, coast away in a lopsided 3+2 rhythm.
    x=.08*air(t,280,1800)*np.exp(-t*15)*ramp(t/.006)
    dab(x,.002,.47*tap(346,.65))
    dab(x,.073,.21*tap(691,.7))
    dab(x,.143,.57*horn(196,.43))
    dab(x,.550,.75*horn(261.6256,.86))
    dab(x,1.32,.29*horn(523.25,.32))
    ph=phase(48+20*ramp(t/1.86)-6*ramp((t-2.0)/3))
    chug=phase(3.4+3.5*ramp(t/1.67))
    churn=.4+.6*(.5+.5*np.sin(chug))**2
    x+=env(t,.55,2.05,4.85)*churn*(.13*np.sin(ph)+.13*np.sin(2*ph+.3)+.07*np.sin(3*ph)+.03*np.sin(5*ph)+.062*air(t,100,470))
    wash=air(t,470,3250)+.28*air(t,2850,5400)
    x+=.052*env(t,1.25,2.23,4.98)*wash*(.78+.21*np.sin(3.15*t)+.18*np.sin(chug))
    for i in range(23):
        a=.23+i*.145+.14*(1-math.exp(-.4*i))
        dab(x,a,(.064 if i%5 in (0,3) else .027)*tap(180+11*(i%5),.91))
    return x
def puff():
    t=time(3.00)
    # Cork and accordion-like upward punch. A quick major sixth fan under paper.
    ph=phase(143+535*np.exp(-t*29)-65*ramp(t/.14))
    x=.86*np.sin(ph)*env(t,.004,.13,.17)*np.exp(-t*6)
    x+=env(t,.013,.23,.28)*(.245*air(t,180,1400)+.105*air(t,1700,7350))*np.exp(-t*3)
    for i,f in enumerate([523.25,659.26,783.99,1046.50,1318.51]):
        u=time(.80)
        p=phase(f*(1-.19*np.exp(-u*60)+.002*np.sin(24*u)))
        y=(np.sin(p)+.32*np.sin(2*p)+.18*np.sin(3.01*p))*np.exp(-u*(6.4+1.24*i))
        dab(x,.041+i*.039,.31*env(u,.003,.15,.80)*y)
    # Individual folded strips, turning and losing speed, gliding down as the spray thins.
    x+=.057*air(t,1300,5700)*env(t,.15,1.84,2.91)
    for i in range(114):
        when=.082+2.51*rng.random()**1.45
        d=rng.uniform(.041,.209)
        u=time(d)
        crinkle=air(u,rng.uniform(760,2200),rng.uniform(3350,8200))
        flap=(.5+.5*np.cos(2*np.pi*(rng.uniform(16,31)*u-23*u*u)))**2
        dab(x,when,.088*(1-when/3.45)*crinkle*flap*env(u,.009,d*.68,d))
    return x
def save(name,x,target):
    dry=x.copy()
    for dt,gain in [(.072,.105),(.121,.07),(.229,.03)]:
        dab(x,dt,dry*gain)
    x=signal.sosfilt(signal.butter(2,43,fs=RATE,btype="highpass",output="sos"),x)
    x=np.tanh(1.2*x)*env(np.arange(len(x))/RATE,.001,.088,len(x)/RATE)
    x*=10**(target/20)/np.max(np.abs(signal.resample_poly(x,4,1)))
    x=np.round(x*32767).astype('<i2')
    with wave.open(str(OUT/(name+'.wav')),'wb') as w:
        w.setparams((1,2,RATE,len(x),'NONE','not compressed'));w.writeframes(x.tobytes())
    xf=x.astype(float)/32768
    db=lambda a:round(20*math.log10(max(a,1e-10)),2)
    return dict(bytes=len(x)*2,duration_s=len(x)/RATE,peak4x_db=db(abs(signal.resample_poly(xf,4,1)).max()),
        rms_db=db(np.mean(xf**2)**.5),rms_500ms_db=[db(np.mean(a**2)**.5) for a in np.array_split(xf,round(len(xf)*2/RATE))])
if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    print(json.dumps(dict(castoff=save("castoff",castoff(),-9),puff=save("puff",puff(),-7)),indent=2))
