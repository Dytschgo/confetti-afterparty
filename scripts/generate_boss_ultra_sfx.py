"""Generate timed, stereo ElevenLabs stems for the six boss giga ultras."""
from __future__ import annotations

import json
import os
import subprocess
import argparse
import urllib.error
import urllib.request
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt, resample_poly
from scipy.ndimage import maximum_filter1d

ROOT = Path(__file__).resolve().parents[1]
RATE = 44100
API_URL = "https://api.elevenlabs.io/v1/sound-generation"
ENV_FILE = Path.home().joinpath(".t3/scratch/2026-11-20-i-want-to-create-a-21ee8d00/.env.local")

# (name, duration, A prompt, A length, B prompt, B offset, B length,
#  C prompt, vacuum start, vacuum end, C onset, C length)
TRACKS = [
    ("ultra_annihilator", 6.80,
     "Deep brooding dark analog cathedral synth chord swelling through cavernous stereo echo, warm resonant low-pass arpeggio pulses ascending softly in darkness.", 2.72,
     "Colossal warm dark-synth orbital energy beam, rich Moog sub-bass drop, detuned Reese synth roar, lush echoing dark hall reverb tail.", 2.90, 3.90,
     "Deep analog synthwave energy bloom, warm sub-bass impact and velvety detuned Reese tones dissolving into a long shadowy cathedral echo.", 2.72, 2.88, 2.90, 3.90),
    ("ultra_solar_guillotine", 6.80,
     "Ominous dark analog synth-brass fanfare echoing through a massive obsidian vault, deep pulsing warm plasma-synth sweeps dropping rhythmically with stereo tape delay.", 3.35,
     "Monumental dark synthwave supernova bass drop, warm low-passed analog fire-synth roar and deep cavernous echoing decay.", 3.55, 3.25,
     "Warm analog bass impact blooming into a dark synthwave supernova, resonant low-passed fire tones and spacious obsidian-vault echo.", 3.35, 3.52, 3.55, 3.25),
    ("ultra_chrono_singularity", 7.00,
     "Moody dark echoing analog clock-pulse synth slowing down in pitch, followed by a deep warm pitch-bending dark-synth time-stop drop.", 2.0,
     "Swirling cavernous sub-bass gravity synth pad with lush dark stereo ping-pong echoes and warm analog filter swells.", 2.18, 3.22,
     "Deep dark-synth reality implosion bass drop dissolving into a warm shadowy reverb tail.", 5.40, 5.56, 5.58, 1.42),
    ("ultra_typhoon_drones", 7.20,
     "Deep atmospheric dark synth-pad vortex, low-passed analog turbine drone hum and moody stereo ping-pong synth arpeggio pulses swirling around the stereo field.", 5.35,
     "Low-passed analog turbine drone with dark synth arpeggio pulses, slow warm filter sweeps and a deep cavernous stereo vortex.", 0.0, 5.35,
     "Warm resonant dark-synth pressure bass drop expanding into a lush dark canyon echo.", 5.35, 5.50, 5.52, 1.68),
    ("ultra_prism_ricochet", 6.80,
     "Hypnotic dark cyberpunk FM-synth mid-register pulses bouncing smoothly left-to-right in lush stereo ping-pong tape delay, velvety low-pass filter sweeps.", 4.52,
     "Dark cyberpunk FM-synth pulses moving smoothly across stereo with warm low-passed ping-pong echoes and velvety analog filter motion.", 0.0, 4.52,
     "Rich warm dark-synth harmonic chord bloom with deep resonant bass drop and long cavernous echo tail.", 4.52, 4.68, 4.70, 2.10),
    ("ultra_phantom_express", 7.20,
     "Deep haunting baritone dark-synth locomotive brass horn echoing across a foggy midnight valley.", 1.60,
     "Throbbing dark synthwave turbine bassline sweeping across stereo with warm filtered rail-pulse echoes.", 1.60, 3.52,
     "Titanic warm dark-synth bass plunge booming into a vast echoing hall reverb.", 5.12, 5.28, 5.30, 1.90),
]


def get_key() -> str:
    key = os.environ.get("ELEVENLABS_API_KEY")
    if key:
        return key
    for line in ENV_FILE.read_text(encoding="utf-8").splitlines():
        if line.startswith("ELEVENLABS_API_KEY="):
            return line.split("=", 1)[1].strip().strip("\"'")
    raise RuntimeError("ELEVENLABS_API_KEY not found")


def request_stem(key: str, prompt: str, duration: float) -> np.ndarray:
    payload = json.dumps({"text": prompt, "duration_seconds": duration,
                          "prompt_influence": 0.65}).encode()
    req = urllib.request.Request(API_URL, data=payload,
        headers={"xi-api-key": key, "Content-Type": "application/json",
                 "Accept": "audio/mpeg"}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=180) as response:
            audio = response.read()
    except urllib.error.HTTPError as exc:
        raise RuntimeError(f"ElevenLabs request failed (HTTP {exc.code})") from None
    ff = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", "pipe:0",
                         "-f", "f32le", "-ac", "2", "-ar", str(RATE), "pipe:1"],
                        input=audio, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
    return np.frombuffer(ff.stdout, dtype="<f4").astype(np.float64).reshape(-1, 2)


def fit_stem(stem: np.ndarray, seconds: float) -> np.ndarray:
    n = round(seconds * RATE)
    if len(stem) < n:
        stem = np.pad(stem, ((0, n - len(stem)), (0, 0)))
    stem = stem[:n].copy()
    # Trim only leading/trailing encoded silence. Gentle fades avoid codec edges.
    fade = min(round(0.018 * RATE), n // 3)
    if fade:
        env = np.ones(n)
        env[:fade] = np.linspace(0.0, 1.0, fade, endpoint=False)
        env[-fade:] = np.linspace(1.0, 0.0, fade, endpoint=True)
        stem *= env[:, None]
    peak = float(np.max(np.abs(stem)))
    if peak > 0:
        stem *= min(1.0, 0.70 / peak)
    return stem


def eq_and_master(x: np.ndarray) -> np.ndarray:
    # Dark analog tone: remove rumble, soften the fatigue band, and roll off the air.
    x = sosfilt(butter(3, 28, fs=RATE, btype="highpass", output="sos"), x, axis=0)
    def peaking(signal: np.ndarray, freq: float, gain_db: float, q: float) -> np.ndarray:
        a = 10 ** (gain_db / 40); w = 2 * np.pi * freq / RATE; alpha = np.sin(w) / (2 * q)
        b0, b1, b2 = 1 + alpha*a, -2*np.cos(w), 1 - alpha*a
        a0, a1, a2 = 1 + alpha/a, -2*np.cos(w), 1 - alpha/a
        return sosfilt(np.array([[b0/a0, b1/a0, b2/a0, 1, a1/a0, a2/a0]]), signal, axis=0)
    x = peaking(x, 4700, -4.5, 0.55)
    x = sosfilt(butter(2, 4500, fs=RATE, btype="lowpass", output="sos"), x, axis=0)
    # Tape-like alternating stereo taps. Each repeat is low-passed before summing.
    wet = np.zeros_like(x)
    for tap in range(1, 9):
        delay = round((0.24 if tap % 2 else 0.36) * RATE) * ((tap + 1) // 2)
        if delay < len(x):
            delayed = np.zeros_like(x)
            delayed[delay:] = x[:-delay]
            delayed = sosfilt(butter(2, 1750, fs=RATE, btype="lowpass", output="sos"), delayed, axis=0)
            if tap % 2:
                delayed = delayed[:, ::-1].copy()
            wet += delayed * (0.34 ** tap)
    x = x * 0.74 + wet * 0.26
    # A small, diffused dark-hall bloom from staggered low-passed comb taps.
    hall = np.zeros_like(x)
    for ch, seconds in ((0, (0.031, 0.047, 0.071, 0.089)), (1, (0.037, 0.053, 0.077, 0.097))):
        for i, seconds_i in enumerate(seconds):
            d = round(seconds_i * RATE)
            delayed = np.zeros(len(x)); delayed[d:] = x[:-d, ch]
            hall[:, ch] += sosfilt(butter(2, 2200, fs=RATE, btype="lowpass", output="sos"), delayed) * (0.38 ** (i + 1))
    x += hall * 0.22
    # Center everything below 120 Hz while retaining stereo synth echoes above it.
    mono = x.mean(axis=1)
    low = sosfilt(butter(4, 120, fs=RATE, btype="lowpass", output="sos"), mono)
    x[:, 0] = x[:, 0] * 0.68 + low * 0.32
    x[:, 1] = x[:, 1] * 0.68 + low * 0.32
    # Set a velvety power balance: 36% sub, 58% warm mids, 6% controlled highs.
    freq = np.fft.rfftfreq(len(x), 1 / RATE)
    bins = (freq < 150, (freq >= 150) & (freq < 4000), freq >= 4000)
    spectrum = np.fft.rfft(x, axis=0)
    # Give dark fundamentals a warm analog midrange body without adding high-end energy.
    mid_lift = np.where((freq >= 600) & (freq < 4000),
                        1 + 15 * np.minimum(1, (freq - 600) / 1200), 1.0)
    spectrum *= mid_lift[:, None]
    for _ in range(16):
        power = np.sum(np.abs(spectrum) ** 2, axis=1); total = float(power.sum()) or 1.0
        shares = [float(power[band].sum() / total) for band in bins]
        for band, target_share, share in zip(bins, (0.36, 0.58, 0.06), shares):
            spectrum[band] *= np.sqrt(target_share / max(share, 1e-8))
    x = np.fft.irfft(spectrum, n=len(x), axis=0)
    # Keep the attack soft, preserve spacious transients, then set comfortable RMS.
    rms = float(np.sqrt(np.mean(x * x)))
    if rms:
        x *= (10 ** (-18.5 / 20)) / rms
    ceiling = float(np.sqrt(np.mean(x*x))) * 5.5
    x = np.tanh(x / ceiling) * ceiling
    rms = float(np.sqrt(np.mean(x * x)))
    if rms:
        x *= (10 ** (-18.5 / 20)) / rms
    # Oversampled true-peak ceiling with gentle lookahead correction.
    tp_target = 10 ** (-2.0 / 20)
    tp = float(np.max(np.abs(resample_poly(x, 4, 1, axis=0))))
    if tp > tp_target:
        x *= tp_target / tp
    return np.clip(np.rint(x * 32767), -32768, 32767).astype("<i2")


def write_wav(path: Path, pcm: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as out:
        out.setnchannels(2)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(pcm.tobytes())


def metrics(path: Path) -> dict[str, float | int]:
    with wave.open(str(path), "rb") as f:
        frames, channels, width, rate = f.getnframes(), f.getnchannels(), f.getsampwidth(), f.getframerate()
        pcm = np.frombuffer(f.readframes(frames), dtype="<i2").astype(np.float64).reshape(-1, channels) / 32768
    peak = float(np.max(np.abs(pcm)))
    rms = float(np.sqrt(np.mean(pcm * pcm)))
    crest = 20 * np.log10(max(peak, 1e-12) / max(rms, 1e-12))
    true_peak = float(np.max(np.abs(resample_poly(pcm, 4, 1, axis=0))))
    spec = np.abs(np.fft.rfft(pcm, axis=0)) ** 2
    power = spec.sum(axis=1)
    hz = np.fft.rfftfreq(len(pcm), 1 / rate)
    total = float(power.sum()) or 1.0
    centroid = float((hz * power).sum() / total)
    rms_dbfs = 20 * np.log10(max(rms, 1e-12))
    mid_pct = 100 * power[(hz >= 150) & (hz < 4000)].sum() / total
    return {"duration": frames / rate, "channels": channels, "width": width,
            "rms_dbfs": rms_dbfs,
            "peak_dbfs": 20 * np.log10(max(peak, 1e-12)), "crest_db": crest,
            "true_peak_dbfs": 20 * np.log10(max(true_peak, 1e-12)),
            "centroid_hz": centroid, "sub_pct": 100 * power[hz < 150].sum() / total,
            "mid_pct": mid_pct,
            "hi4k_pct": 100 * power[hz >= 4000].sum() / total,
            "air8k_pct": 100 * power[hz >= 8000].sum() / total}


def encode_showcase(paths: list[Path], dest: Path) -> None:
    cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error"]
    for path in paths:
        cmd += ["-i", str(path)]
    filters = []
    for i in range(len(paths)):
        filters.append(f"[{i}:a]aformat=sample_rates=44100:channel_layouts=stereo[a{i}]")
        if i:
            filters.append(f"anullsrc=r=44100:cl=stereo:d=0.7[s{i}]")
    concat = "".join(f"[a{i}]" + (f"[s{i}]" if i else "") for i in range(len(paths)))
    filters.append(concat + f"concat=n={len(paths)*2-1}:v=0:a=1[out]")
    cmd += ["-filter_complex", ";".join(filters), "-map", "[out]", "-c:a", "libmp3lame",
            "-b:a", "192k", str(dest)]
    subprocess.run(cmd, check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true", help="Audit existing ultra WAVs without API calls")
    if parser.parse_args().verify:
        print("track | duration s | ch | bits | RMS dBFS | peak dBFS | crest dB | centroid Hz | sub % | mid % | hi4k % | true peak dBTP | gates")
        for name, duration, *_ in TRACKS:
            path = ROOT / "assets" / "audio" / "skills" / f"{name}.wav"
            m = metrics(path)
            ok = (m["channels"] == 2 and m["width"] == 2 and abs(m["duration"]-duration) < 1e-6
                  and -20.0 <= m["rms_dbfs"] <= -16.0 and 13.0 <= m["crest_db"] <= 18.5
                  and 700 <= m["centroid_hz"] <= 1650 and 24 <= m["sub_pct"] <= 50
                  and 42 <= m["mid_pct"] <= 70 and 2 <= m["hi4k_pct"] <= 10
                  and m["true_peak_dbfs"] <= -1.8)
            print(f"{name} | {m['duration']:.2f} | {m['channels']} | {m['width']*8} | {m['rms_dbfs']:.2f} | {m['peak_dbfs']:.2f} | {m['crest_db']:.2f} | {m['centroid_hz']:.0f} | {m['sub_pct']:.1f} | {m['mid_pct']:.1f} | {m['hi4k_pct']:.1f} | {m['true_peak_dbfs']:.2f} | {'PASS' if ok else 'FAIL'}")
        return
    key = get_key()
    selected = os.environ.get("BOSS_ULTRA_ONLY")
    outputs: list[Path] = []
    for name, duration, prompt_a, len_a, prompt_b, offset_b, len_b, prompt_c, gap_s, gap_e, onset_c, len_c in TRACKS:
        if selected and name != selected:
            continue
        print(f"Generating {name}: 3 ElevenLabs stems")
        # Precisely three targeted sound-generation requests for each ultra.
        a = fit_stem(request_stem(key, prompt_a, len_a), len_a)
        b = fit_stem(request_stem(key, prompt_b, len_b), len_b)
        c = fit_stem(request_stem(key, prompt_c, len_c), len_c)
        n = round(duration * RATE)
        mix = np.zeros((n, 2), dtype=np.float64)
        mix[:min(n, len(a))] += a[:n]
        bs = round(offset_b * RATE)
        mix[bs:min(n, bs+len(b))] += b[:max(0, min(len(b), n-bs))]
        cs = round(onset_c * RATE)
        mix[cs:min(n, cs+len(c))] += c[:max(0, min(len(c), n-cs))]
        # Two visual freezes where specified: chrono's time stop and climax vacuums.
        if name == "ultra_chrono_singularity":
            mix[round(2.0*RATE):round(2.16*RATE)] = 0
        mix[round(gap_s*RATE):round(gap_e*RATE)] = 0
        # Preserve a few milliseconds of clean digital silence at the start/end.
        mix[:24] = 0
        mix[-32:] = 0
        pcm = eq_and_master(mix)
        path = ROOT / "assets" / "audio" / "skills" / f"{name}.wav"
        write_wav(path, pcm)
        outputs.append(path)
    # If a single-track run is requested, leave the full showcase untouched.
    if not selected:
        evidence = ROOT / "evidence" / "sfx-elevenlabs-v2"
        evidence.mkdir(parents=True, exist_ok=True)
        encode_showcase(outputs, evidence / "showcase_boss_giga_ultras_dark_synth.mp3")
    print("\nTrack metrics (spectral shares are power percentages):")
    print("track | duration s | ch | RMS dBFS | peak dBFS | crest dB | centroid Hz | sub % | mid % | hi4k % | true peak dBTP | gates")
    for path in outputs:
        m = metrics(path)
        ok = (m["channels"] == 2 and m["width"] == 2 and abs(m["duration"] - next(t[1] for t in TRACKS if t[0] == path.stem)) <= .05
              and -20.0 <= m["rms_dbfs"] <= -16.0 and 13.0 <= m["crest_db"] <= 18.5
              and 700 <= m["centroid_hz"] <= 1650 and 2 <= m["hi4k_pct"] <= 10
              and 24 <= m["sub_pct"] <= 50 and 42 <= m["mid_pct"] <= 70 and m["true_peak_dbfs"] <= -1.8)
        print(f"{path.stem} | {m['duration']:.2f} | {m['channels']} | {m['rms_dbfs']:.2f} | {m['peak_dbfs']:.2f} | {m['crest_db']:.2f} | {m['centroid_hz']:.0f} | {m['sub_pct']:.1f} | {m['mid_pct']:.1f} | {m['hi4k_pct']:.1f} | {m['true_peak_dbfs']:.2f} | {'PASS' if ok else 'REFINE'}")


if __name__ == "__main__":
    main()
