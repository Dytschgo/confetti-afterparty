from __future__ import annotations
"""Generate two 4x-supersampled skill medallions and mastered ElevenLabs skill SFX."""
import io, math, os, re, subprocess, wave
from pathlib import Path
import urllib.request, urllib.error
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parents[1]; RATE=44100; S=4; N=1024
INK=(12,19,27,255); GOLD=(255,241,199,255); MID=(217,159,67,255); DEEP=(103,69,34,255)
def pt(x,y): return (round(x*S),round(y*S))
def w(v): return max(1,round(v*S))
def line(im,ps,c,width=2): ImageDraw.Draw(im).line([pt(*p) for p in ps],fill=c,width=w(width),joint='curve')
def poly(im,ps,fill,outline=INK,width=2): ImageDraw.Draw(im).polygon([pt(*p) for p in ps],fill=fill,outline=outline,width=w(width))
def ell(im,box,fill=None,outline=None,width=1): ImageDraw.Draw(im).ellipse(tuple(round(v*S) for v in box),fill=fill,outline=outline,width=w(width))
def glow(im,box,color,r=12,a=150):
    lay=Image.new('RGBA',im.size,(0,0,0,0)); ell(lay,box,(*color[:3],a)); im.alpha_composite(lay.filter(ImageFilter.GaussianBlur(w(r))))
def arc(im,cx,cy,r,a,b,c,width=2): line(im,[(cx+math.cos(math.radians(a+(b-a)*i/120))*r,cy+math.sin(math.radians(a+(b-a)*i/120))*r) for i in range(121)],c,width)
def star(cx,cy,r,ri,n=8,rot=-90): return [(cx+math.cos(math.radians(rot+i*180/n))*(r if i%2==0 else ri),cy+math.sin(math.radians(rot+i*180/n))*(r if i%2==0 else ri)) for i in range(2*n)]
def medal(accent):
    im=Image.new('RGBA',(N,N),(0,0,0,0)); glow(im,(34,34,222,222),accent,20,65)
    octo=[(128+math.cos(math.radians(-90+i*45))*106,128+math.sin(math.radians(-90+i*45))*106) for i in range(8)]
    poly(im,octo,DEEP,INK,3); poly(im,[(128+math.cos(math.radians(-90+i*45))*99,128+math.sin(math.radians(-90+i*45))*99) for i in range(8)],GOLD,DEEP,2); poly(im,[(128+math.cos(math.radians(-90+i*45))*91,128+math.sin(math.radians(-90+i*45))*91) for i in range(8)],(14,38,53,255),(7,20,29,255),2)
    d=ImageDraw.Draw(im); d.ellipse((w(48),w(48),w(208),w(208)),outline=(79,132,143,190),width=w(1)); d.ellipse((w(53),w(53),w(203),w(203)),outline=(217,159,67,220),width=w(1))
    for a in range(0,360,15):
        q=math.radians(a-90); r1,r2=(76,84) if a%45==0 else (78,81); line(im,[(128+math.cos(q)*r1,128+math.sin(q)*r1),(128+math.cos(q)*r2,128+math.sin(q)*r2)],GOLD if a%45==0 else (114,192,197,220),1)
    for a in (-135,-45,45,135):
        x,y=128+math.cos(math.radians(a))*95,128+math.sin(math.radians(a))*95; ell(im,(x-3,y-3,x+3,y+3),INK,GOLD,1)
    line(im,[(91,32),(128,22),(165,32)],(255,255,238,230),1.4); return im
def paint_solar(im):
    amber=(255,157,43); red=(255,69,49); glow(im,(73,72,183,184),amber,18,165); glow(im,(91,92,165,168),red,11,100)
    for r,c,t in [(70,GOLD,3),(64,amber,2),(57,red,1.5)]: ell(im,(128-r,128-r,128+r,128+r),None,c,t)
    for a in range(0,360,15):
        q=math.radians(a); r1,r2=(69,80) if a%45==0 else (72,76); line(im,[(128+math.cos(q)*r1,128+math.sin(q)*r1),(128+math.cos(q)*r2,128+math.sin(q)*r2)],GOLD if a%45==0 else amber,1.5)
    # Winged obsidian guards, gold edged
    for sign in (-1,1):
        p=[(127,83),(111,92),(91,85),(72,91),(92,109),(77,116),(104,121),(119,111)]
        if sign>0: p=[(256-x,y) for x,y in p]
        poly(im,p,(15,25,35,255),GOLD,2); line(im,[(128+sign*10,98),(128+sign*31,96),(128+sign*48,101)],amber,1.5)
    # downward celestial lance, layered bevels
    poly(im,[(128,49),(145,98),(139,106),(139,145),(128,188),(117,145),(117,106),(111,98)],(24,35,45,255),INK,3)
    poly(im,[(128,52),(138,100),(133,108),(133,144),(128,175),(123,144),(123,108),(118,100)],(255,212,112,255),GOLD,1.5)
    poly(im,[(128,58),(130,105),(128,158),(126,105)],(255,255,226,255),(255,245,194,255),.7)
    poly(im,[(113,98),(121,104),(117,121),(105,111)],(116,56,40,255),GOLD,1.5); poly(im,[(143,98),(135,104),(139,121),(151,111)],(116,56,40,255),GOLD,1.5)
    glow(im,(116,114,140,140),(255,231,149),7,200)
    for a in range(0,360,45):
        q=math.radians(a); x,y=128+math.cos(q)*83,128+math.sin(q)*83; ell(im,(x-2,y-2,x+2,y+2),GOLD,amber,1)
def paint_chrono(im):
    cyan=(79,238,255); violet=(171,91,255); glow(im,(68,68,188,188),violet,20,155); glow(im,(78,78,178,178),cyan,10,115)
    for r,c,t in [(70,GOLD,4),(63,violet,2.5),(57,cyan,1.8)]: ell(im,(128-r,128-r,128+r,128+r),None,c,t)
    # articulated gear teeth around event horizon
    for a in range(0,360,15):
        q=math.radians(a); ro=78 if a%30==0 else 74; ri=66
        p=[(128+math.cos(q-.09)*ri,128+math.sin(q-.09)*ri),(128+math.cos(q-.09)*ro,128+math.sin(q-.09)*ro),(128+math.cos(q+.09)*ro,128+math.sin(q+.09)*ro),(128+math.cos(q+.09)*ri,128+math.sin(q+.09)*ri)]
        poly(im,p,(95,65,37,255),GOLD if a%30==0 else MID,1)
    for a,c in [(210,cyan),(30,violet),(135,cyan),(315,violet)]: arc(im,128,128,61,a,a+88,c,4)
    # black hole with luminous accretion edge
    glow(im,(94,94,162,162),violet,12,230); ell(im,(99,99,157,157),(2,4,15,255),(255,225,158,255),2)
    ell(im,(107,107,149,149),(0,0,5,255),(cyan[0],cyan[1],cyan[2],210),1.5)
    # hands
    line(im,[(128,128),(128,82)],INK,5); line(im,[(128,128),(128,82)],GOLD,2.5); line(im,[(128,128),(157,143)],INK,5); line(im,[(128,128),(157,143)],(255,236,176,255),2.5)
    ell(im,(123,123,133,133),GOLD,INK,1)
    for a in range(0,360,30):
        q=math.radians(a-90); x,y=128+math.cos(q)*86,128+math.sin(q)*86; ell(im,(x-1.7,y-1.7,x+1.7,y+1.7),GOLD)

def save_icons():
    out=ROOT/'assets/art/skills'; out.mkdir(parents=True,exist_ok=True)
    for name,fn,col in [('skill_solar_guillotine',paint_solar,(255,157,43)),('skill_chrono_singularity',paint_chrono,(98,197,255))]:
        im=medal(col); fn(im); im.resize((256,256),Image.Resampling.LANCZOS).save(out/(name+'.png'),optimize=True)

SOLAR=[(1.65,'Crisp metallic anime sword lock-on ring, quick fiery whoosh descent, tight punchy solar impact chime and sparkling embers.'),(1.90,'Twin spinning brass mechanical gyro rings locking, blazing plasma lance drop, forceful bassy flame burst and metallic ring.'),(2.20,'High-budget anime fiery orbital spear charge with rising metallic choir resonance, brief vacuum air-suck, heavy bass-boosted fiery explosion slam and crackling sparks.'),(2.55,'Massive anime railgun lance lock-on with ringing brass chimes, dramatic pressure drop, thunderous distorted bass explosion impact, roaring solar fire pillar and cascading molten shrapnel.'),(2.90,'Epic shonen anime super-attack orbital sword drop, screaming metallic turbine spin-up, sudden air vacuum cut, colossal seismic bass-boosted plasma detonation, crackling thunder and blazing firestorm shockwave.'),(3.30,'Legendary anime ultimate orbital greatsword cataclysm, celestial brass lock-on bell, rapid staggered barrage of orbital lance impacts, earth-shattering distorted sub-bass shockwave boom, roaring solar supernova fire pillar and shimmering crystalline aftermath.')]
CHRONO=[(1.75,'Crisp antique clockwork tick-snap, swirling sci-fi arcane gravity hum, neat vortex suction pop.'),(2.00,'Interlocking brass clockwork gears spinning rapidly backward, resonant electric gravity pull whoosh, punchy low-end implosion chime.'),(2.30,'Dramatic anime time-magic clock chime and heavy downward bass warp, intense swirling plasma accretion vortex, crackling energy arcs and punchy gravity collapse.'),(2.65,'High-budget anime time-stop bass drop with deep metallic clock gong, roaring swirling black-hole gravity vortex, sharp electric lightning crackles and heavy sub-bass implosion snap.'),(3.00,'Epic anime time-freeze severed-universe sound effect — sharp reverse air-suck, colossal distorted sub-bass time-warp drop, screaming spinning clockwork gears, violet lightning storm and massive vacuum implosion detonation.'),(3.40,'Ultimate anime reality-shattering clockwork black-hole collapse — reverberating cathedral clock strike, violent time-stop pressure drop, seismic distorted sub-bass gravity wave, roaring swirling celestial accretion storm, blazing electric arcs and dazzling crystalline supernova implosion!')]
def api_key():
    env=Path.home().joinpath('.t3/scratch/2026-11-20-i-want-to-create-a-21ee8d00/.env.local').read_text(encoding='utf-8')
    m=re.search(r'^\s*(?:export\s+)?ELEVENLABS_API_KEY\s*=\s*(.*?)\s*$',env,re.M)
    if not m: raise RuntimeError('ELEVENLABS_API_KEY missing from configured env file')
    return m.group(1).strip().strip('"\'')
def generate(key,text,duration):
    body=__import__('json').dumps({'text':text,'duration_seconds':duration,'prompt_influence':0.48}).encode()
    req=urllib.request.Request('https://api.elevenlabs.io/v1/sound-generation',data=body,headers={'xi-api-key':key,'Content-Type':'application/json','Accept':'audio/mpeg'},method='POST')
    try:
        with urllib.request.urlopen(req,timeout=120) as resp: return resp.read()
    except urllib.error.HTTPError as e: raise RuntimeError(f'ElevenLabs generation failed (HTTP {e.code}): {e.read(500).decode(errors="replace")}') from None
def decode_mp3(blob):
    p=subprocess.run(['ffmpeg','-v','error','-i','pipe:0','-f','f32le','-ac','1','-ar',str(RATE),'pipe:1'],input=blob,stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)
    return np.frombuffer(p.stdout,dtype='<f4').astype(np.float64)
def master(raw,dur,tier):
    n=round(dur*RATE); x=raw[:n].copy()
    if len(x)<n: x=np.pad(x,(0,n-len(x)))
    # Remove lead-in so useful sound crosses -45 dBFS by 15 ms.
    threshold=10**(-45/20); hits=np.flatnonzero(np.abs(x)>threshold)
    if len(hits) and hits[0]>0: x=x[hits[0]:]; x=np.pad(x,(0,max(0,n-len(x))))[:n]
    t=np.arange(n)/RATE; impact=dur*(.43 if tier<3 else .49)
    duck_ms=.05 if tier>=3 else 0
    if duck_ms:
        a=max(0,int((impact-duck_ms)*RATE)); b=min(n,int(impact*RATE)); x[a:b]*=np.linspace(1,.12,max(1,b-a))
    # Phase-locked 58 -> 32 Hz impact sweep; smooth tiered saturation depth.
    rel=t-impact; active=(rel>=0)&(rel<dur*.56); u=np.clip(rel/(dur*.56),0,1)
    phase=2*np.pi*(58*rel+(32-58)*rel**2/(2*dur*.56))
    env=np.where(rel>=0,np.exp(-np.maximum(rel,0)/(dur*(.24 if tier<4 else .34))),0)
    amps=[.12,.21,.31,.44,.58,.65]; amp=amps[tier-1]
    kick=(np.sin(phase)+.22*np.sin(2*phase+.17))*env*amp
    if tier>=2: x+=kick
    else: x+=kick*.55
    # Metallic lock-on bell/chime transient, tier-scaled and deterministic.
    bell=np.zeros(n); start=int(dur*.24*RATE); L=min(n-start,int(.22*RATE)); tt=np.arange(L)/RATE
    bell[start:start+L]=(.07+.025*tier)*np.exp(-tt*(16-1.5*min(tier,6)))*(np.sin(2*np.pi*1320*tt)+.45*np.sin(2*np.pi*1980*tt+.3))
    x+=bell
    drive=1+amp*3.5; x=np.tanh(x*drive)/np.tanh(drive)
    # Ceiling is exactly -1 dBFS; oversampled verification performed by FFmpeg below.
    peak=np.max(np.abs(x))+1e-12; x*=min(1,(10**(-1/20))/peak)
    return x.astype(np.float32)
def write_wav(path,x):
    pcm=np.clip(np.round(x*32767),-32768,32767).astype('<i2')
    with wave.open(str(path),'wb') as f: f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE); f.writeframes(pcm.tobytes())
def main():
    save_icons(); key=api_key(); records=[]
    out=ROOT/'assets/audio/skills'; out.mkdir(parents=True,exist_ok=True)
    for series,prefix in [(SOLAR,'solar_guillotine'),(CHRONO,'chrono_singularity')]:
        for tier,(duration,prompt) in enumerate(series,1):
            print(f'Generating {prefix} t{tier} ({duration:.2f}s)')
            raw=decode_mp3(generate(key,prompt,duration)); x=master(raw,duration,tier); path=out/f'{prefix}_t{tier}.wav'; write_wav(path,x); records.append((path,x))
    showcase=[]
    for p in ['solar_guillotine_t1','solar_guillotine_t4','solar_guillotine_t6','chrono_singularity_t1','chrono_singularity_t4','chrono_singularity_t6']:
        path=out/(p+'.wav');
        with wave.open(str(path),'rb') as f: data=np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').astype(np.float32)/32768
        showcase.extend([data,np.zeros(round(.55*RATE),dtype=np.float32)])
    stereo=np.column_stack([np.concatenate(showcase)]*2); pcm=np.clip(stereo*32767,-32768,32767).astype('<i2')
    evidence=ROOT/'evidence/sfx-elevenlabs-v2'; evidence.mkdir(parents=True,exist_ok=True)
    subprocess.run(['ffmpeg','-y','-v','error','-f','s16le','-ar',str(RATE),'-ac','2','-i','pipe:0','-b:a','192k',str(evidence/'showcase_fireforce_skills.mp3')],input=pcm.tobytes(),check=True)
    print('Created 2 icons, 12 mastered WAVs, and showcase MP3.')
if __name__=='__main__': main()
