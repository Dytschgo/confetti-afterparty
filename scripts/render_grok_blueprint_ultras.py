"""Render the Grok Boss Ultra score. Requires NumPy, SciPy, Numba and FFmpeg.

python scripts/render_grok_blueprint_ultras.py --fetch   # populate external cache
python scripts/render_grok_blueprint_ultras.py           # offline render from cache
python scripts/render_grok_blueprint_ultras.py --verify  # offline PCM and MP3 audit

Supply --blueprint PATH on another machine. Copy grok_el_cache next to the JSON
for the same takes. Re-generating a missing take from the service is stochastic.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.error
import urllib.request
import wave
from collections import Counter

import numpy as np
from numba import njit
from scipy import signal
from scipy.ndimage import maximum_filter1d

ROOT = Path(__file__).resolve().parents[1]
SCORE = Path.home().joinpath(".t3/userdata/providers/antigravity/ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32/antigravity-acp/brain/4d3c7f11-6eec-4eef-9f04-1837e2d917a7/scratch/showcase/grok_sound_blueprint.json")
ENV_FILE = Path.home().joinpath(".t3/scratch/2026-11-20-i-want-to-create-a-21ee8d00/.env.local")
OUT = ROOT / "assets/audio/skills"
SHOWCASE = ROOT / "evidence/sfx-elevenlabs-v2/showcase_boss_giga_ultras_grok_blueprint.mp3"
RATE = 44100
SUITE = dict(zip(("ultra_annihilator", "ultra_solar_guillotine", "ultra_chrono_singularity",
                  "ultra_typhoon_drones", "ultra_prism_ricochet", "ultra_phantom_express"),
                 (6.8, 6.8, 7.0, 7.2, 6.8, 7.2)))
REPEATED = ("pillar seat", "train crossfire pass")


def samples(seconds):
    return round(seconds * RATE)


def get_key():
    key = os.environ.get("ELEVENLABS_API_KEY")
    if key:
        return key
    if ENV_FILE.is_file():
        for line in ENV_FILE.read_text(encoding="utf-8").splitlines():
            if line.startswith("ELEVENLABS_API_KEY="):
                return line.split("=", 1)[1].strip().strip("\"'")
    raise SystemExit("ElevenLabs credentials unavailable")


def load_score(path):
    score = json.loads(path.read_text(encoding="utf-8"))
    meta, suite = score["meta"], score["ultras"]
    if [(t["id"], t["duration"]) for t in suite] != list(SUITE.items()):
        raise ValueError("Unexpected suite order, output names or durations")
    if sum(len(t["events"]) for t in suite) != 239:
        raise ValueError("Incomplete score")
    for track in suite:
        events, name = track["events"], track["id"]
        if (len(events) != meta["event_counts"][name] or
                sum(e["layer_type"] == "elevenlabs" for e in events) != meta["elevenlabs_counts"][name]):
            raise ValueError(f"Invalid event count for {name}")
        for e in events:
            if not 0 <= e["t_start"] < e["t_end"] <= track["duration"]:
                raise ValueError(f"Invalid event time for {name}")
    return meta, suite


def plan_stems(suite, cache):
    """Bind all forty cues to twenty-two content-addressed source recordings."""
    requests = {}
    for track in suite:
        counts = Counter()
        for e in track["events"]:
            if e["layer_type"] != "elevenlabs":
                continue
            role = e["sound_role"]
            index = counts[role]
            counts[role] += 1
            prompt = e["elevenlabs_prompt"]
            if role in REPEATED:
                take = index % 3
                prompt = re.sub(r"block \d+ of 12", "block", prompt)
                prompt = re.sub(r"Train \d+ (?:locomotive|car \d+)", "One train carriage", prompt)
                # Different materials give the three round-robin slots distinct attacks.
                materials = (("basalt", "slate", "granite") if role == "pillar seat"
                             else ("heavy locomotive", "loaded wagon", "low freight bogie"))
                prompt += f" Single immediate {materials[take]} impact." if role == "pillar seat" else (
                    f" Single immediate {materials[take]} pass.")
                e["semitones"] = (-0.5, 0.15, -0.2, 0.5, -0.35, 0.28, 0, -0.12,
                                   0.42, -0.26, 0.36, -0.46)[index]
            # The sequencer, not the generator, handles absolute picture times.
            prompt = re.sub(r" (?:from |between |at )?\d+\.\d+(?: (?:to|and) \d+\.\d+)? ?s(?:econds)?\b", "", prompt)
            prompt += " Close dry foley, immediate onset, no music, no delay, no reverb."
            payload = json.dumps(dict(text=prompt, model_id="eleven_text_to_sound_v2",
                                      duration_seconds=max(0.5, round(e["t_end"] - e["t_start"] + .08, 3)),
                                      prompt_influence=.65), sort_keys=True).encode()
            tag = hashlib.sha256(payload).hexdigest()[:16]
            filename = cache / f"{role.replace(' ', '_')}_{tag}.mp3"
            e["stem"] = filename
            requests[filename] = payload
    if len(requests) != 22:
        raise ValueError(f"Unexpected source count {len(requests)}, refusing to spend credits")
    return requests


def decode(data, channels=1):
    proc = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-f", "f32le",
                           "-ac", str(channels), "-ar", str(RATE), "pipe:1"],
                          input=data, capture_output=True, check=True)
    return np.frombuffer(proc.stdout, dtype="<f4").astype(float)


def fetch(requests):
    missing = [(path, data) for path, data in requests.items() if not path.exists()]
    calls = 0
    if missing:
        key = get_key()
    for path, data in missing:
        path.parent.mkdir(exist_ok=True)
        req = urllib.request.Request("https://api.elevenlabs.io/v1/sound-generation",
                                     data=data, headers={"xi-api-key": key, "Content-Type": "application/json",
                                                         "Accept": "audio/mpeg"})
        calls += 1
        print(f"Request {calls}/{len(missing)}  {path.name}", flush=True)
        try:
            with urllib.request.urlopen(req, timeout=180) as response:
                audio = response.read()
        except urllib.error.HTTPError as err:
            raise SystemExit(f"ElevenLabs HTTP {err.code}, stopped after {calls} calls") from None
        except Exception:
            raise SystemExit(f"ElevenLabs transfer failed after {calls} calls") from None
        if not np.any(decode(audio)):
            raise ValueError("Empty recording")
        path.write_bytes(audio)
    print(f"API calls: {calls}, cache hits: {len(requests) - calls}")



def gain(db):
    return 10 ** (db / 20)


def rms(x):
    return np.sqrt(np.mean(x * x))


def db(x):
    return 20 * np.log10(x) if x > 0 else -np.inf


def smooth(t):
    return .5 - .5 * np.cos(np.pi * np.clip(t, 0, 1))


def filtered(x, hz, kind="lowpass", order=2):
    return signal.sosfilt(signal.butter(order, hz, fs=RATE, btype=kind, output="sos"), x, axis=0)


def is_hole(e):
    return "vacuum" in e["sound_role"] or e["sound_role"] == "time freeze"


def boundaries(e):
    return samples(e["t_start"]), samples(e["t_end"])


def trim(x):
    # Find the first real waveform, not the largest transient. Discard codec pre-roll.
    onset = np.flatnonzero(np.abs(x) >= .065 * np.max(np.abs(x)))
    if not onset.size or not np.any(x):
        raise ValueError("Silent source")
    return x[onset[0]:]


def dry_source(e, stems, n):
    x = stems[e["stem"]]
    if e.get("semitones"):
        ratio = 2 ** (-e["semitones"] / 12)
        x = signal.resample_poly(x, round(1000 * ratio), 1000)
    x = trim(x)
    x = np.pad(x[:n], (0, max(0, n - len(x))))
    if is_hole(e):
        x = filtered(x, 310, order=4)
    elif e["sound_role"] == "echo tail":
        x = filtered(x, 1800)
    return x / max(rms(x) * 2, np.max(np.abs(x)) / 2)


@njit
def ladder(x, low, high, resonance, rate):
    """Two trapezoidal-integrator SVFs in series, tuning updated every sample."""
    a = b = c = d = 0.
    out = np.empty_like(x)
    for i, sample in enumerate(x):
        g = np.tan(np.pi / rate * (low + (high - low) * i / (len(x) - 1)))
        # Butterworth pole pairs with variable damping on the resonant pair.
        k = 1.847759
        v = (a + g * (sample - b)) / (1 + g * (g + k))
        y = b + g * v
        a, b = 2 * v - a, 2 * y - b
        k = .765367 * (1 - resonance)
        v = (c + g * (y - d)) / (1 + g * (g + k))
        z = d + g * v
        c, d = 2 * v - c, 2 * z - d
        out[i] = z
    return out


def oscillator(e, n, rng, ceiling):
    """Additive synthesis with a fixed partial set for the entire linear glide."""
    s = e["synth_spec"]
    osc = s["osc"]
    f0, f1 = s["pitch_hz_start"], s["pitch_hz_end"]
    t = np.arange(n) / RATE
    phase = 2 * np.pi * t * (f0 + .5 * (f1 - f0) * t / t[-1])
    sub = np.sin(phase * .5)
    # The highest cutoff in the score is 900 Hz. Retain partials past the
    # transition band, leaving room for both detuning and tape saturation.
    limit = int(min(2 * ceiling, RATE * .45) / (max(f0, f1) * 2 ** (8 / 1200)))
    resonance = .5 if e["sound_role"] == "bass drop" else .35

    def sweep(x):
        return ladder(x, min(s["filter_hz_start"], ceiling), min(s["filter_hz_end"], ceiling),
                      resonance, RATE)

    if osc == "sine_sub":
        x = sweep(np.sin(phase) + gain(-6) * sub)
    elif osc == "square_sub":
        # Fourier series of a 30% duty bipolar pulse, excluding its DC term.
        x = np.zeros(n)
        for k in range(1, limit + 1):
            x += (4 / np.pi / k * np.sin(.3 * np.pi * k)) * np.cos(k * (phase - .3 * np.pi))
        x = sweep(x) + gain(-6) * sub
    elif osc == "triangle_dark":
        x = np.zeros(n)
        for k in range(1, limit + 1, 2):
            x += (8 / np.pi**2 * (-1)**(k // 2) / k**2) * np.sin(k * phase)
        x = sweep(x)
    elif osc == "lp_noise":
        x = sweep(rng.standard_normal(n))
        x *= .36 / rms(x)
    elif osc == "saw_reese":
        voices = []
        for cents in (-8, 8):
            p = phase * 2 ** (cents / 1200) + rng.uniform(-.6, .6)
            x = np.zeros(n)
            for k in range(1, limit + 1):
                x += 2 / (np.pi * k) * np.sin(k * p)
            voices.append(sweep(x))
        mid = .5 * (voices[0] + voices[1]) + gain(-4) * sweep(sub)
        side = .32 * (voices[0] - voices[1])
        return np.column_stack((mid + side, mid - side))
    else:
        raise ValueError(osc)
    return x[:, None]


def voice(e, stems, rng, ceiling):
    start, end = boundaries(e)
    n = end - start
    t = np.arange(n) / RATE
    u = t / t[-1]
    role = e["sound_role"]
    if "stem" in e:
        x = dry_source(e, stems, n)[:, None]
        pan = np.zeros(n)
    else:
        x = oscillator(e, n, rng, ceiling)
        s = e["synth_spec"]
        path = [s["pan_start"], s["pan_end"]]
        if "via boss" in e["visual_cue"]:
            path.insert(1, 0.)
        pan = np.interp(u, np.linspace(0, 1, len(path)), path)
    angle = (pan + 1) * np.pi / 4
    attack, release = (.002, .080) if role in ("bass drop", "crater crack") else (.008, .040)
    env = smooth(t / attack) * smooth((t[-1] - t) / release)
    if "6 Hz sine-sub tremolo" in e["visual_cue"]:
        env *= 1 + .4 * np.sin(12 * np.pi * t)
    if role == "rotor bed":
        env *= 1 + .32 * np.sin(6 * np.pi * t)
    if role == "echo tail":
        env *= (1 - smooth(u)) ** .7
    if role == "shockwave dome":
        env *= 1 - .65 * smooth(u)
    if role == "pillar tone":
        env *= smooth(t / .14) * smooth((t[-1] - t) / .43)
    if role == "bass drop":
        env *= 1 + .65 * np.exp(-t / .065)
    return x * np.column_stack((np.cos(angle), np.sin(angle))) * (gain(e["gain_db"]) * env[:, None])


@njit
def ping_pong(send, left, right, feedback, cutoff, rate):
    """Cross-feed the opposite tap through a two-pole tape head on every pass."""
    wet = np.zeros_like(send)
    alpha = 1 - np.exp(-2 * np.pi * cutoff / rate)
    a = b = c = d = 0.
    for i in range(len(send)):
        if i >= left:
            j = i - left
            a += alpha * (send[j, 0] + wet[j, 1] * feedback - a)
            b += alpha * (a - b)
            wet[i, 0] = b
        if i >= right:
            j = i - right
            c += alpha * (send[j, 1] + wet[j, 0] * feedback - c)
            d += alpha * (c - d)
            wet[i, 1] = d
    return wet


def hall_ir(m, rng):
    """Stereo diffuse reflection field with 23 ms pre-delay and an RT60 envelope."""
    t = np.arange(samples(m["reverb_decay_s"])) / RATE
    decay = smooth((t - .023) / .065) * .001 ** (t / m["reverb_decay_s"])
    ir = rng.normal(size=(len(t), 2)) * decay[:, None]
    ir /= np.sqrt(np.sum(ir**2, axis=0))
    for channel in range(2):
        for ms in (23, 37, 51, 73, 97, 119):
            ir[samples((ms + rng.uniform(0, 4)) / 1000), channel] += rng.choice([-1, 1]) * .18
    return filtered(filtered(ir, 135, "highpass"), m["echo_lpf_hz"], order=4)


def scene(track, stems, rng, ceiling):
    """Partition dry, delay and hall at each choke so no prior state can return."""
    m = track["mastering"]
    length = samples(track["duration"])
    dry = np.zeros((length, 2))
    breath = np.zeros_like(dry)
    sends = {}
    holes = [boundaries(e) for e in track["events"] if is_hole(e)]
    count = 0
    for e in track["events"]:
        a, b = boundaries(e)
        x = voice(e, stems, rng, ceiling)
        count += 1
        if is_hole(e):
            # Only the scored, near-silent dry intake is allowed in the hole.
            breath[a:b] += x
            continue
        dry[a:b] += x
        # Identical linear delay lines can sum their inputs after per-event sends.
        delay = e.get("echo_delay_ms") or m["echo_l_ms"]
        if delay not in sends:
            sends[delay] = np.zeros_like(dry)
        sends[delay][a:b] += x * e["echo_wet"]
    ir = hall_ir(m, rng)
    out = np.zeros_like(dry)
    gate = np.zeros(length)
    start = 0
    for a, b in holes + [(length, length)]:
        end = a - samples(.040) if a < length else length
        part = dry[start:end].copy()
        for delay, send in sends.items():
            part += ping_pong(send[start:end], samples(delay / 1000), samples(1.5 * delay / 1000),
                              m["echo_feedback"], m["echo_lpf_hz"], RATE)
        room = signal.oaconvolve(part, ir, axes=0)[:len(part)]
        out[start:end] = part + m["reverb_wet"] * room
        fade = samples(.006)
        gate[start:end] = 1.
        gate[end-fade:end] = smooth(np.linspace(1, 0, fade))
        if start:
            gate[start:start+fade] = smooth(np.linspace(0, 1, fade))
        if b > a:
            breath[a:a+fade] *= smooth(np.linspace(0, 1, fade))[:, None]
            breath[b-fade:b] *= smooth(np.linspace(1, 0, fade))[:, None]
        start = b
    # Avoid wrapping a decaying hall into the first cue during zero-phase EQ.
    first = min(boundaries(e)[0] for e in track["events"])
    gate[:first] = 0.
    gate[first:first+fade] *= smooth(np.linspace(0, 1, fade))
    out[-samples(.120):] *= smooth(np.linspace(1, 0, samples(.120)))[:, None]
    return out * gate[:, None], breath, gate, count


def spectrum(x):
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    power = np.sum(np.abs(np.fft.rfft(x, axis=0)) ** 2, axis=1)
    return hz, power / power.sum()


def shares(x):
    hz, power = spectrum(x)
    return np.array([power[hz < 120].sum(), power[(hz >= 120) & (hz < 1500)].sum(),
                     power[(hz >= 1500) & (hz < 4000)].sum(), power[hz >= 4000].sum()])


def shelf(x, corner):
    """RBJ high shelf, -6 dB, slope 1."""
    a = gain(-3)
    w = 2 * np.pi * corner / RATE
    c = np.cos(w)
    beta = np.sqrt(2 * a) * np.sin(w)
    p, q = a + 1, a - 1
    b = a * np.array([p + q*c + beta, -2*(q + p*c), p + q*c - beta])
    return signal.lfilter(b, [p - q*c + beta, 2*(q - p*c), p - q*c - beta], x, axis=0)


def unit(x):
    return x / max(1e-12, rms(x))


def contact_texture(source, n, rng):
    """Overlap dry drum grains for the tape's textured upper partials.

    The contact layer follows the played notes. No independent noise floor,
    and no replay of a whole transient at an unscored point in the timeline.
    """
    size = samples(.032)
    window = np.hanning(size)
    texture = np.zeros((n + 2*size, 2))
    source = filtered(source, 550, "highpass", 4)
    for ch in range(2):
        for i in range(0, n + size, size // 4):
            pos = rng.integers(0, len(source) - size)
            grain = source[pos:pos+size]
            texture[i:i+size, ch] += window * unit(grain) * rng.choice([-1, 1])
    return texture[size:size+n]


def master_bands(x, source, ceiling, rng):
    """Parallel tape drive, voiced mids and dry contact detail.

    Keep the raw sub clean. Derive additional harmonics on a 4x oversampled
    path. End the presence band before 3 kHz and take air only from the dry
    recording above 6.5 kHz. No positive EQ in the fatigue band.
    """
    x = unit(filtered(x, 20, "highpass"))
    drive = unit(filtered(filtered(x, 800, order=4), 160, "highpass"))
    up = signal.resample_poly(drive, 4, 1, axis=0)
    tape = signal.resample_poly(np.tanh(2.4 * up), 1, 4, axis=0)
    touch = contact_texture(source, len(x), rng)
    # Follow the short-time energy of the mix, including all moving sends.
    env = np.sqrt(np.maximum(0., signal.fftconvolve(np.mean(x*x, axis=1),
                    np.hanning(881) / 440, mode="same")))
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    raw, sat, grain = [np.fft.rfft(y, axis=0) for y in (x, tape, touch * env[:, None])]
    # Smooth complementary crossovers avoid ringing at short event edges.
    def lp(a, b):
        return (1 - smooth((hz - a) / (b - a)))[:, None]

    def band(z, mask):
        return unit(np.fft.irfft(z * mask, n=len(x), axis=0))

    bass = lp(93, 151)
    body = lp(370, 800)
    warmth = lp(1120, 1730)
    presence = lp(ceiling - 160, ceiling + 200)
    low = band(raw, bass)
    mid = (band(raw, (1 - bass) * body) +
           1.04 * band(sat, (1 - body) * warmth) +
           .42 * band(grain, (1 - body) * warmth))
    upper = (band(sat, (1 - warmth) * presence) +
             .85 * band(grain, (1 - warmth) * presence))
    air = band(grain, (1 - lp(6500, 7700)) * lp(8800, 11600))

    def center_sub(y):
        y = shelf(y, ceiling)
        side = (y[:, 0] - y[:, 1]) * .5
        side = np.fft.irfft(np.fft.rfft(side) * (1 - lp(120, 180)[:, 0]), n=len(y))
        mono = y.mean(axis=1)
        return unit(np.column_stack((mono + side, mono - side)))

    return [center_sub(y) for y in (low, mid, upper, air)]


def limit(x, target, ceiling):
    """Stereo-linked lookahead gain reduction, with a cosine-smoothed knee."""
    amplitude = gain(target)
    x = unit(x) * amplitude
    look = samples(.005)
    oversampled = signal.resample_poly(x, 4, 1, axis=0)
    peaks = np.max(np.abs(oversampled).reshape(len(x), 8), axis=1)
    maxima = maximum_filter1d(peaks, 2*look + 1)
    kernel = np.hanning(2*look + 1) / look
    cap = gain(ceiling - .025)
    scale = 1.
    for _ in range(18):
        reduction = np.minimum(1., cap / np.maximum(1e-10, scale * maxima))
        control = 1 + signal.fftconvolve(reduction - 1, kernel, mode="same")
        y = x * (scale * control[:, None])
        correction = amplitude / rms(y)
        scale *= correction
        if abs(correction - 1) < 1e-6:
            break
    return y


def true_peak(x):
    return np.max(np.abs(signal.resample_poly(x, 4, 1, axis=0)))


def master(track, meta, scene_data, stems, rng):
    mix, breath, gate, count = scene_data
    m = track["mastering"]
    drum = next(stems[e["stem"]] for e in track["events"]
                if "stem" in e and e["sound_role"] == "crater crack")
    bands = master_bands(mix, drum, meta["harshness_ceiling_hz"], rng)
    # Master to the closest permitted RMS when the score requests more level.
    target = min(m["target_rms_db"], -16.501)
    ceiling = meta["peak_ceiling_dbfs"]
    goals = np.array([m["sub_target_pct"], m["mid_target_pct"], m["hi_target_pct"] - 1.8, 1.8]) / 100
    weights = np.sqrt(goals)
    # Re-check band shares after the linked limiter. Never level up a quiet section.
    for _ in range(9):
        y = sum(w * b for w, b in zip(weights, bands)) * gate[:, None]
        y += breath.mean(axis=1, keepdims=True) * .20 / rms(mix)
        mastered = limit(y, target, ceiling)
        actual = shares(mastered)
        if np.max(abs(goals - actual)) < .00025:
            break
        weights *= np.sqrt(goals / actual)
    tp = true_peak(mastered)
    mastered *= min(1, gain(ceiling - .01) / tp)
    return np.rint(mastered * 32768).astype("<i2"), count


def audit_pcm(track, pcm):
    x = pcm.astype(float) / 32768
    level, peak, tp = db(rms(x)), db(np.max(np.abs(x))), db(true_peak(x))
    crest = peak - level
    hz, power = spectrum(x)
    centroid = np.sum(hz * power)
    sub, mid, upper, high = shares(x) * 100
    a, b = next(boundaries(e) for e in track["events"] if e["sound_role"] == "bass drop")
    climax = db(rms(x[a:b]))
    vacuums = [climax - db(rms(x[slice(*boundaries(e))])) for e in track["events"] if is_hole(e)]
    side = np.abs(np.fft.rfft((x[:, 0] - x[:, 1]) / 2)) ** 2
    mono = np.abs(np.fft.rfft(x.mean(axis=1))) ** 2
    sub_side = db(np.sqrt(side[hz < 120].sum() / mono[hz < 120].sum()))
    m = track["mastering"]
    checks = {
        "frames": len(pcm) == samples(track["duration"]),
        "level": -20.5 <= level <= -16.5,
        "peak": peak <= -3.0 and tp <= -2.5,
        "crest": 13 <= crest <= 18.5,
        "centroid": 600 <= centroid <= 1500,
        "highs": 1 <= high <= 8,
        "vacuum": min(vacuums) >= 24,
        "bands": max(abs(sub - m["sub_target_pct"]), abs(mid - m["mid_target_pct"]),
                     abs(upper + high - m["hi_target_pct"])) <= .2,
        "stereo": sub_side < -30 and side.sum() > .001 * mono.sum(),
    }
    fails = [name for name, passed in checks.items() if not passed]
    holes = "/".join(f"{v:.2f}" for v in vacuums)
    status = "FAIL " + ",".join(fails) if fails else "PASS"
    print(f"{track['id']:26} {len(pcm)/RATE:.2f} {level:7.3f} {peak:6.2f} {tp:6.2f} "
          f"{crest:6.2f} {centroid:7.2f} {sub:6.2f} {mid:6.2f} {high:5.2f} {holes:>12} "
          f"{sub_side:6.1f} {status}", flush=True)
    return not fails


def write_wav(path, pcm):
    with wave.open(str(path), "wb") as stream:
        stream.setparams((2, 2, RATE, len(pcm), "NONE", "not compressed"))
        stream.writeframes(pcm.tobytes())


def read_wav(path):
    with wave.open(str(path), "rb") as stream:
        if (stream.getnchannels(), stream.getsampwidth(), stream.getframerate(),
                stream.getcomptype()) != (2, 2, RATE, "NONE"):
            raise ValueError(f"{path.name}: expected stereo 16-bit PCM at {RATE} Hz")
        return np.frombuffer(stream.readframes(stream.getnframes()), dtype="<i2").reshape(-1, 2)


def encode(tracks):
    silence = bytes(samples(.7) * 4)
    data = silence.join(pcm.tobytes() for pcm in tracks)
    SHOWCASE.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE),
                    "-ac", "2", "-i", "pipe:0", "-c:a", "libmp3lame", "-b:a", "192k",
                    str(SHOWCASE)], input=data, check=True)


def audit_showcase(tracks):
    meta = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
        "stream=codec_name,bit_rate,sample_rate,channels", "-of", "json", str(SHOWCASE)
    ]))["streams"][0]
    audio = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(SHOWCASE),
                                     "-f", "f32le", "pipe:1"])
    x = np.frombuffer(audio, dtype="<f4").reshape(-1, 2)
    if (meta["codec_name"], int(meta["bit_rate"]), int(meta["sample_rate"]), meta["channels"]) != (
            "mp3", 192000, RATE, 2):
        raise ValueError("Expected stereo 192 kbps MP3 at 44.1 kHz")
    pos = 0
    for i, pcm in enumerate(tracks):
        if i:
            # Ignore a codec frame at either boundary of each digital pause.
            if np.max(abs(x[pos+1152:pos+samples(.7)-1152])) > .0001:
                raise ValueError("Unexpected audio between tracks")
            pos += samples(.7)
        seg = x[pos:pos+len(pcm)]
        if len(seg) != len(pcm) or np.corrcoef(seg.ravel(), pcm.ravel())[0, 1] < .95:
            raise ValueError(f"Showcase does not match track {i+1}")
        pos += len(pcm)
    if len(x) != pos:
        raise ValueError("Unexpected showcase duration")
    print(f"Showcase PASS: {pos/RATE:.2f} s, 192 kbps MP3, stereo, five 0.70 s gaps")


HEADER = "Track                         s     RMS   Peak     TP  Crest      Hz   Sub%   Mid%  Hi4k%  Vacuum (dB) LFside"


def verify(suite):
    print("44100 Hz stereo PCM16. Power bands <120, 120-1500, >=4000 Hz. Vacuum depths in score order.")
    print(HEADER)
    tracks = [read_wav(OUT / f"{t['id']}.wav") for t in suite]
    results = [audit_pcm(t, pcm) for t, pcm in zip(suite, tracks)]
    audit_showcase(tracks)
    if not all(results):
        raise SystemExit("WAV audit failed")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--blueprint", type=Path, default=SCORE)
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--verify", action="store_true", help="Check files without opening any stems or credentials")
    mode.add_argument("--fetch", action="store_true", help="Download missing takes only (up to 22 calls)")
    args = cli.parse_args()
    meta, suite = load_score(args.blueprint)
    if args.verify:
        return verify(suite)
    requests = plan_stems(suite, args.blueprint.parent / "grok_el_cache")
    if args.fetch:
        return fetch(requests)
    if any(not path.exists() for path in requests):
        raise SystemExit("Incomplete cache. Use --fetch to request missing stems.")
    stems = {path: decode(path.read_bytes()) for path in requests}
    if len({hashlib.sha256(x.tobytes()).digest() for x in stems.values()}) != len(stems):
        raise ValueError("Duplicate recordings")
    rendered = []
    total = 0
    print(HEADER)
    for i, track in enumerate(suite):
        rng = np.random.default_rng(1902 + i)
        data = scene(track, stems, rng, meta["harshness_ceiling_hz"])
        pcm, count = master(track, meta, data, stems, rng)
        total += count
        rendered.append(pcm)
        if not audit_pcm(track, pcm):
            raise SystemExit("Failed preflight. No outputs written.")
    print(f"Rendered {total}/239 events with {len(stems)} cached stems and 0 new calls.")
    for track, pcm in zip(suite, rendered):
        write_wav(OUT / f"{track['id']}.wav", pcm)
    encode(rendered)
    verify(suite)


if __name__ == "__main__":
    main()
