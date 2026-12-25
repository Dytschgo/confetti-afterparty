"""Author the offline procedural foley and check PCM files without playback."""

import argparse
from array import array
from dataclasses import dataclass
import json
import math
from pathlib import Path
import random
import struct
import subprocess
import sys
import wave


DIRECTORY = Path(__file__).resolve().parent
RATE = 24_000
CROSSFADE = round(0.030 * RATE)


@dataclass(frozen=True)
class Clip:
    duration: float
    peak_dbfs: int
    loop: bool = False


CLIPS = {
    "ui_focus": Clip(0.105, -18),
    "ui_click": Clip(0.135, -12),
    "ui_back": Clip(0.155, -15),
    "ui_denied": Clip(0.110, -22),
    "shop_vac_buy": Clip(0.300, -10),
    "shop_upgrade": Clip(0.275, -12),
    "shop_denied": Clip(0.170, -22),
    "vac_start": Clip(0.400, -11),
    "vac_idle": Clip(3.000, -14, True),
    "vac_loaded": Clip(3.000, -16, True),
    "vac_stop": Clip(0.400, -14),
    "vac_paper": Clip(0.240, -16),
    "vac_paper_02": Clip(0.195, -17),
    "vac_paper_03": Clip(0.275, -16),
    "door_locked": Clip(0.300, -17),
    "door_latch": Clip(0.220, -12),
    "door_open": Clip(0.820, -15),
    "door_close": Clip(0.940, -12),
    "room_tone": Clip(3.000, -25, True),
    "hand_paper": Clip(0.155, -19),
    "hand_paper_02": Clip(0.175, -19),
    "hand_paper_03": Clip(0.195, -19),
    "bag_full": Clip(0.235, -13),
    "station_dock": Clip(0.325, -14),
    "cash_commit": Clip(0.290, -15),
    "relic_found": Clip(0.300, -16),
    "photo_complete": Clip(0.205, -17),
    "fan_blast": Clip(2.800, -10),
}

# Source windows, in seconds, from the ElevenLabs take named after each cue.
# The vacuum start also uses the procedural motor rise under its generated click.
LOCAL_EDITS = {
    "ui_click": ((0.151, 0.276),),
    "shop_vac_buy": ((0.014, 0.079), (0.188, 0.402)),
    "vac_start": ((0.235, 0.326),),
    "vac_idle": ((0.0, 3.0),),
    "vac_loaded": ((0.0, 3.0),),
    "vac_stop": ((0.0, 0.400),),
    "vac_paper": ((0.375, 0.615),),
    "door_latch": ((0.024, 0.237),),
    "door_open": ((0.0, 0.560),),
    "door_close": ((0.0, 0.440),),
    "room_tone": ((0.0, 3.0),),
}

SWITCH_FREQUENCIES = {
    "ui_focus": (1240, 890), "ui_click": (890, 600), "ui_back": (680, 405),
    "ui_denied": (410, 260), "shop_vac_buy": (870, 620),
    "shop_upgrade": (790, 575), "shop_denied": (335, 230),
}


def sine(cycles):
    return math.sin(math.tau * cycles)


def ease(x):
    x = min(1.0, max(0.0, x))
    return 0.5 - 0.5 * math.cos(math.pi * x)


def contact(time, onset, frequency, decay, noise):
    t = time - onset
    if t < 0:
        return 0.0
    body = sine(frequency * t) + 0.24 * sine(frequency * 2.37 * t)
    return ease(t / 0.0015) * (body * math.exp(-t / decay) + noise * math.exp(-t / 0.006))


def switch(cue, t, noise):
    press, release = SWITCH_FREQUENCIES[cue]
    sample = contact(t, 0.005, press, 0.009, noise)
    sample += 0.35 * contact(t, 0.023, release, 0.012, noise)
    if cue in ("shop_vac_buy", "shop_upgrade"):
        token = 1510 if cue == "shop_vac_buy" else 1120
        sample += 0.72 * contact(t, 0.063, token, 0.024, noise)
        sample += 0.40 * contact(t, 0.080, token * 1.51, 0.016, noise)
    return sample


def paper(t, phase, noise):
    sample = 0.0
    for onset, duration, level in ((0.006, 0.054, 1.0), (0.041, 0.075, 0.64), (0.096, 0.075, 0.46)):
        offset = t - onset * (1 + 0.15 * phase)
        envelope = ease(offset / 0.007) * ease((duration - offset) / 0.035)
        grain = 0.8 + 0.2 * sine((93 + phase * 9) * offset)
        sample += envelope * grain * level * noise
    return sample


def door(cue, t, noise, low):
    if cue == "door_locked":
        return contact(t, 0.011, 430, 0.013, noise * 0.9) + 0.71 * contact(t, 0.091, 310, 0.018, noise)
    if cue == "door_latch":
        return contact(t, 0.008, 580, 0.018, noise) + 0.52 * contact(t, 0.057, 960, 0.013, noise)
    swing = ease(t / 0.13) * ease((0.59 - t) / 0.26)
    hinge = 0.08 * sine(199 * t + 9 * t * t) + 0.025 * sine(293 * t - 17 * t * t)
    sample = swing * (hinge + 0.34 * noise + 0.26 * low)
    if cue == "door_close":
        sample += contact(t, 0.51, 105, 0.041, noise * 0.66)
        sample += 0.28 * contact(t, 0.546, 560, 0.020, noise)
    else:
        sample += 0.29 * contact(t, 0.012, 155, 0.024, noise)
    return sample


def motor(cue, t, duration, noise, low):
    t_ratio = t / duration
    if cue == "vac_start":
        phase = t * (63 + 74 * t_ratio)
        amplitude = ease(t / 0.070) * ease((duration - t) / 0.055)
    elif cue == "vac_stop":
        phase = t * (137 - 46 * t_ratio)
        amplitude = ease(t / 0.014) * (1.0 - t_ratio) ** 1.55
    else:
        pitch = 119 if cue == "vac_loaded" else 137
        phase = pitch * t + 0.10 * sine(2.2 * t)
        amplitude = 0.95 + 0.05 * sine(1.45 * t)
    rotor = 0.29 * sine(phase) + 0.12 * sine(phase * 2) + 0.07 * sine(phase * 5)
    airflow = 0.50 * noise + 0.22 * low
    if cue == "vac_loaded":
        rotor *= 0.58
        airflow *= 1.5 + 0.24 * sine(16 * t) + 0.13 * sine(24.3 * t)
    return amplitude * (rotor + airflow)


def hand_paper(t, variant, grain, body):
    pinch = ease((t - 0.004) / 0.004) * ease((0.042 - t) / 0.030)
    fold_time = t - (0.032 + 0.011 * variant)
    fold = ease(fold_time / 0.009) * ease((0.080 - fold_time) / 0.068)
    flutter = 0.66 + 0.34 * sine((94 + variant * 13) * fold_time)
    return pinch * (0.52 * grain + 0.64 * body) + fold * flutter * (0.43 * grain + 0.70 * body)


def progress_contact(cue, t, grain, body):
    if cue == "bag_full":
        return (contact(t, 0.008, 103, 0.036, 0.30 * body)
                + 0.34 * contact(t, 0.039, 163, 0.027, 0.42 * grain))
    if cue == "station_dock":
        slide = ease((t - 0.008) / 0.015) * ease((0.12 - t) / 0.060)
        return (0.58 * slide * body + contact(t, 0.074, 188, 0.027, body)
                + 0.68 * contact(t, 0.119, 680, 0.015, grain))
    if cue == "cash_commit":
        return (contact(t, 0.006, 1070, 0.027, grain)
                + 0.46 * contact(t, 0.026, 1730, 0.036, 0.33 * grain)
                + 0.30 * contact(t, 0.087, 720, 0.016, 0.35 * body))
    if cue == "relic_found":
        return (0.67 * contact(t, 0.009, 474, 0.021, grain)
                + contact(t, 0.048, 916, 0.039, 0.5 * body)
                + 0.23 * contact(t, 0.068, 1417, 0.044, 0.24 * grain))
    return (contact(t, 0.005, 1450, 0.008, grain)
            + 0.50 * contact(t, 0.021, 710, 0.017, grain)
            + 0.22 * contact(t, 0.063, 466, 0.015, body))


def stage_fan(t, grain, body, low):
    relay = 0.24 * contact(t, 0.008, 577, 0.013, grain)
    spool_time = max(0.0, t - 0.034)
    acceleration_time = 0.58
    # Integrate the speed ramp so the rotor phase stays continuous into the steady section.
    ramp_time = min(spool_time, acceleration_time)
    phase = 26 * ramp_time + 40 * ramp_time**2 / (2 * acceleration_time)
    phase += 66 * (spool_time - ramp_time)
    tail_time = max(0.0, t - 2.26)
    phase -= 24 * tail_time**2
    rotor = (0.50 * sine(phase) + 0.21 * sine(2 * phase) + 0.08 * sine(5 * phase))
    rotor_envelope = ease(spool_time / 0.16) * ease((2.76 - t) / 0.50)
    blast = ease((t - 0.17) / 0.36) * ease((2.51 - t) / 0.48)
    gust = (0.77 + 0.16 * sine(2.8 * t) + 0.07 * sine(7.1 * t))
    air = gust * (0.94 * body + 1.74 * low + 0.20 * grain)
    return relay + rotor_envelope * rotor + blast * air


def synthesize(cue, clip, seed):
    rng = random.Random(seed)
    count = round(clip.duration * RATE)
    low = mid = 0.0
    samples = []
    for i in range(count + CROSSFADE * clip.loop):
        t = i / RATE
        noise = rng.uniform(-1.0, 1.0)
        low += 0.037 * (noise - low)
        mid += 0.21 * (noise - mid)
        if cue.startswith(("ui_", "shop_")):
            sample = switch(cue, t, noise - low)
        elif cue.startswith("vac_paper"):
            sample = paper(t, seed % 3, noise - mid)
        elif cue.startswith("vac_"):
            sample = motor(cue, t, clip.duration, mid - low, low)
        elif cue.startswith("door_"):
            sample = door(cue, t, mid - low, low)
        elif cue == "room_tone":
            sample = 0.24 * sine(49 * t) + 0.10 * sine(97 * t) + 1.6 * low
        elif cue.startswith("hand_paper"):
            sample = hand_paper(t, seed % 3, noise - mid, mid - low)
        elif cue == "fan_blast":
            sample = stage_fan(t, noise - mid, mid - low, low)
        else:
            sample = progress_contact(cue, t, noise - mid, mid - low)
        samples.append(sample)
    return samples


def blend_loop(samples):
    output = samples[CROSSFADE:]
    for i in range(CROSSFADE):
        weight = ease(i / (CROSSFADE - 1))
        output[i - CROSSFADE] = output[i - CROSSFADE] * (1 - weight) + samples[i] * weight
    return output


def pcm_array(payload):
    pcm = array("h")
    pcm.frombytes(payload)
    if sys.byteorder == "big":
        pcm.byteswap()
    return pcm


def fade(samples, attack_ms, release_ms):
    attack = round(attack_ms * RATE / 1000)
    release = round(release_ms * RATE / 1000)
    for i in range(attack):
        samples[i] *= ease(i / (attack - 1))
    for i in range(release):
        samples[-1 - i] *= ease(i / (release - 1))


def edit_take(path, windows, clip):
    raw = subprocess.run([
        "ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(RATE),
        "-af", "highpass=f=36", "-f", "s16le", "-",
    ], capture_output=True, check=True).stdout
    decoded = pcm_array(raw)
    samples = []
    for begin, end in windows:
        first, last = round(begin * RATE), round(end * RATE)
        if last > len(decoded):
            raise ValueError(f"{path.name}: expected source region ending at {end} seconds")
        region = list(decoded[first:last])
        if not clip.loop:
            fade(region, 3, 18)
        samples.extend(region)
    if path.stem == "vac_start":
        click_peak = max(map(abs, samples))
        spool = synthesize("vac_start", clip, 2165)
        spool_peak = max(map(abs, spool))
        for i, click in enumerate(samples):
            spool[i] += 0.62 * spool_peak * click / click_peak
        samples = spool
    return samples


def local_clip(cue, windows):
    original = CLIPS[cue]
    frames = sum(round(end * RATE) - round(begin * RATE) for begin, end in windows)
    if cue == "vac_start":
        frames = round(original.duration * RATE)
    return Clip((frames - CROSSFADE * original.loop) / RATE, original.peak_dbfs, original.loop)


def write_clip(path, samples, clip):
    samples = blend_loop(samples) if clip.loop else samples.copy()
    if not clip.loop:
        fade(samples, 5, 5)
    scale = 32767 * 10 ** (clip.peak_dbfs / 20) / max(map(abs, samples))
    pcm = array("h", (round(sample * scale) for sample in samples))
    if sys.byteorder == "big":
        pcm.byteswap()
    with wave.open(str(path), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        wav.writeframes(pcm.tobytes())
    if clip.loop:
        # RIFF smpl end is the last included sample. Godot detects this loop on import.
        header = (0, 0, round(10**9 / RATE), 60, 0, 0, 0, 1, 0)
        loop = (0, 0, 0, len(pcm) - 1, 0, 0)
        chunk = struct.pack("<4s16I", b"smpl", 60, *header, *loop)
        payload = bytearray(path.read_bytes())
        payload.extend(chunk)
        struct.pack_into("<I", payload, 4, len(payload) - 8)
        path.write_bytes(payload)


def check_clip(path, clip):
    with wave.open(str(path), "rb") as wav:
        if (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) != (1, 2, RATE):
            raise ValueError(f"{path.name}: unexpected PCM format")
        pcm = pcm_array(wav.readframes(wav.getnframes()))

    if len(pcm) != round(clip.duration * RATE) or not any(pcm):
        raise ValueError(f"{path.name}: unexpected frame count {len(pcm)}")
    peak = round(20 * math.log10(max(map(abs, pcm)) / 32767), 3)
    if abs(peak - clip.peak_dbfs) > 0.05 or peak > -6:
        raise ValueError(f"{path.name}: unexpected peak {peak} dBFS")
    rms = round(20 * math.log10(math.sqrt(sum(x * x for x in pcm) / len(pcm)) / 32767), 2)
    result = {"seconds": clip.duration, "peak_dbfs": peak, "rms_dbfs": rms, "bytes": path.stat().st_size}
    if clip.loop:
        tail = path.read_bytes()[-68:]
        if tail[:8] != struct.pack("<4sI", b"smpl", 60) or struct.unpack_from("<6I", tail, 44) != (0, 0, 0, len(pcm) - 1, 0, 0):
            raise ValueError(f"{path.name}: incorrect embedded loop bounds")
        # Also check a player that treats the embedded end index as exclusive.
        jump = max(abs(pcm[0] - pcm[-1]), abs(pcm[0] - pcm[-2]))
        around_seam = pcm[-CROSSFADE:] + pcm[:CROSSFADE]
        nearby_deltas = sorted(abs(b - a) for a, b in zip(around_seam, around_seam[1:]))
        p95 = nearby_deltas[round(0.95 * (len(nearby_deltas) - 1))]
        if jump > p95:
            raise ValueError(f"{path.name}: loop join jump {jump} exceeds nearby p95 {p95}")
        result.update(loop_crossfade_ms=30, seam_jump_pcm=jump, nearby_delta_p95_pcm=p95)
    elif pcm[0] or pcm[-1]:
        raise ValueError(f"{path.name}: expected zero-valued one-shot endpoints")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", action="store_true", help="regenerate the procedural fallback WAVs")
    parser.add_argument("--sources", type=Path, help="build private review WAVs from downloaded ElevenLabs MP3s")
    parser.add_argument("--check-generated", action="store_true", help="also validate private review WAVs")
    args = parser.parse_args()
    report = {}
    for i, (cue, clip) in enumerate(CLIPS.items(), start=1):
        path = DIRECTORY / f"{cue}.wav"
        if args.build:
            write_clip(path, synthesize(cue, clip, 1117 + i * 131), clip)
        report[cue] = check_clip(path, clip)
    if args.sources or args.check_generated:
        local = DIRECTORY / "generated"
        if args.sources:
            local.mkdir(exist_ok=True)
            # Keep private review takes out of automatic Godot imports and exports.
            (local / ".gdignore").touch()
        private_report = {}
        for cue, windows in LOCAL_EDITS.items():
            path = local / f"{cue}.wav"
            clip = local_clip(cue, windows)
            if args.sources:
                samples = edit_take(args.sources / f"{cue}.mp3", windows, CLIPS[cue])
                write_clip(path, samples, clip)
            private_report[cue] = check_clip(path, clip)
        report["local_generated"] = private_report
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
