from __future__ import annotations

"""Generate and master the six Annihilator stage sounds with ElevenLabs."""
from pathlib import Path
import os, re, subprocess, tempfile, json
import requests

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/audio/skills'
SHOW=ROOT/'evidence/sfx-elevenlabs-v2/showcase_annihilator_t1_to_t6.mp3'
ENV=Path.home().joinpath('.t3/scratch/2026-11-20-i-want-to-create-a-21ee8d00/.env.local')
STAGES=[
 (1.5,'Initiate Sigil: crisp crystalline synth-anime magic circle chime ignition, clean quick arcane glyph lock, bright sparkling energy pop.'),
 (1.8,'Twin Concentric Rings: layered twin harmonic anime spell circle activation, spinning crystalline resonance, crisp electric spark crackle and shimmering dissolve. Broader and more resonant than the first stage.'),
 (2.1,'Runic Lattice: rising synth-anime arcane glyph activation with shimmering chordal sweep, sharp crackling blue lightning arcs, energetic magical suction whoosh, denser harmonics.'),
 (2.5,'Orbital Pillar: grand anime magic circle deployment with deep sub-bass ignition, soaring harmonic beam pillar surge, multiple sharp lightning strikes, luminous crystalline burst, powerful wide scale.'),
 (2.8,'Super-Tier Cataclysm: epic super-tier anime spell circle lock-on, cascading metallic arcane chimes, roaring plasma vortex surge, fierce crackling lightning barrage, resonant shockwave boom, massive bass.'),
 (3.2,'OMEGA ANNIHILATOR: jaw-dropping anime ultimate magic circle climax, blazing celestial synth choir-chime lock, colossal sky-beam ignition, thunderous multi-bolt lightning storm, earth-shaking bass drop detonation, dazzling sparkling supernova tail! Maximum scale, harmonic richness and impact.'),
]
def key_from_env():
    for line in ENV.read_text(encoding='utf-8-sig').splitlines():
        m=re.match(r'\s*(?:export\s+)?ELEVENLABS_API_KEY\s*=\s*(.*?)\s*$',line)
        if m: return m.group(1).strip().strip('"\'')
    raise RuntimeError('ELEVENLABS_API_KEY missing from configured env file')

def run(args): subprocess.run(args,check=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
def main():
    OUT.mkdir(parents=True,exist_ok=True); SHOW.parent.mkdir(parents=True,exist_ok=True)
    key=key_from_env(); headers={'xi-api-key':key,'Content-Type':'application/json','Accept':'audio/mpeg'}
    normalized=[]
    with tempfile.TemporaryDirectory(prefix='annihilator_sfx_') as td:
        td=Path(td)
        for i,(duration,prompt) in enumerate(STAGES,1):
            response=requests.post('https://api.elevenlabs.io/v1/sound-generation',headers=headers,json={'text':prompt,'duration_seconds':duration,'prompt_influence':0.45},timeout=180)
            if not response.ok: raise RuntimeError(f'ElevenLabs stage {i} failed: HTTP {response.status_code}')
            src=td/f't{i}.mp3'; src.write_bytes(response.content)
            dst=OUT/f'annihilator_t{i}.wav'
            # Tight leading trim, 44.1 kHz mono PCM, clean -1 dBTP true-peak limit and 80 ms tail fade.
            fade=max(0.05,duration-0.08)
            filt=f"silenceremove=start_periods=1:start_duration=0.02:start_threshold=-45dB:detection=peak,aresample=44100,atrim=0:{duration},asetpts=N/SR/TB,afade=t=out:st={fade}:d=0.08,loudnorm=I=-18:TP=-1.0:LRA=11:linear=true:print_format=none"
            run(['ffmpeg','-y','-hide_banner','-loglevel','error','-i',str(src),'-af',filt,'-ar','44100','-ac','1','-c:a','pcm_s16le',str(dst)])
            normalized.append(dst)
        # Concatenate individually separated clips with 550 ms stereo silence, 192 kbps MP3.
        inputs=[]
        for p in normalized: inputs += ['-i',str(p)]
        for _ in range(5): inputs += ['-f','lavfi','-t','0.55','-i','anullsrc=r=44100:cl=stereo']
        pieces=[]
        for i in range(6): pieces.append(f'[{i}:a]aformat=sample_rates=44100:channel_layouts=stereo[s{i}]')
        for i in range(5): pieces.append(f'[{i+6}:a]anull[sil{i}]')
        seq=''.join(f'[s{i}]'+(f'[sil{i}]' if i<5 else '') for i in range(6))
        pieces.append(seq+f'concat=n=11:v=0:a=1[out]')
        run(['ffmpeg','-y','-hide_banner','-loglevel','error',*inputs,'-filter_complex',';'.join(pieces),'-map','[out]','-c:a','libmp3lame','-b:a','192k',str(SHOW)])
    # Verify metadata and measured peaks without disclosing credentials.
    for p in normalized+[SHOW]:
        probe=subprocess.run(['ffprobe','-v','error','-show_entries','format=duration,size:stream=sample_rate,channels,sample_fmt,bits_per_sample','-of','json',str(p)],check=True,capture_output=True,text=True)
        loud=subprocess.run(['ffmpeg','-hide_banner','-i',str(p),'-af','volumedetect','-f','null','NUL'],capture_output=True,text=True)
        stats=json.loads(probe.stdout); print(p.relative_to(ROOT),stats['format'].get('duration'),stats['format'].get('size'),re.search(r'max_volume: ([^\r\n]+)',loud.stderr).group(1))
if __name__=='__main__': main()
