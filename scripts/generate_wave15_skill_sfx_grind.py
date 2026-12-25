"""Generate, mix, and audit all 36 Wave 15 regular skill effects.

Requires NumPy, SciPy, FFmpeg, and the ElevenLabs credential file.
Run with --verify to audit the published files without using ElevenLabs.
"""
from __future__ import annotations

import argparse
import io
import json
import math
import re
import subprocess
import time
import urllib.error
import urllib.request
import wave
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from scipy import fft, signal
from scipy.ndimage import maximum_filter1d


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets/audio/skills"
SHOWCASE = ROOT / "evidence/sfx-elevenlabs-v2/showcase_all_skills_dark_synth.mp3"
CREDENTIAL_FILE = Path.home().joinpath(
    ".t3/scratch/"
    "2026-11-20-i-want-to-create-a-21ee8d00/.env.local"
)
API_URL = "https://api.elevenlabs.io/v1/sound-generation"
RATE = 44_100
ONSET_THRESHOLD = 10 ** (-45 / 20)
TRUE_PEAK_TARGET = -2.0
GAP = 0.55
STEM_NAMES = ("ignition", "action", "impact")
STEM_DURATIONS = (1.80, 2.60, 2.20)
SHOWCASE_TIERS = (1, 4, 6)


@dataclass(frozen=True)
class Skill:
    durations: tuple[float, ...]
    prompts: tuple[str, str, str]
    bass: tuple[float, float]


SKILLS = {
    "annihilator": Skill(
        (1.55, 1.88, 2.22, 2.57, 2.91, 3.28),
        (
            "Moody dark analog synth pad ignition, sleek warm compact pulse, low baritone tone, "
            "soft attack and subtle shadowy stereo echo, smooth and hypnotic.",
            "Deep resonant low-pass arcane synth pulse grows into a dark plasma sweep, "
            "wide stereo ping-pong tape echo, warm analog synthwave motion, no bright transients.",
            "Warm dark-synth orbital bass drop, deep resonant sub pulse, cinematic layered "
            "analog synth crescendo and cavernous soft reverb tail.",
        ),
        (77, 42),
    ),
    "solar_guillotine": Skill(
        (1.55, 1.90, 2.22, 2.58, 2.94, 3.34),
        (
            "Deep warm analog synth-brass unsheath, dark smooth low-mid swell, restrained "
            "baritone resonance and a short soft stereo tape echo.",
            "Heavy filtered dark-plasma synth sweep, warm analog synth-brass body, "
            "stereo ping-pong tape echoes and a smooth rising cinematic arc.",
            "Resonant warm low-end dark-synth cleave drop, rounded bass impact, "
            "layered analog synth bloom and a long dusky hall reverb tail.",
        ),
        (88, 48),
    ),
    "chrono_singularity": Skill(
        (1.55, 1.90, 2.24, 2.60, 2.95, 3.40),
        (
            "Hypnotic dark echoing analog clock-synth pulse, muted rounded notes, "
            "subtle ticking rhythm without clicks, low-pass tone and warm stereo echo.",
            "Pitch-bending dark sub-synth time-warp vortex, deep resonant analog glide, "
            "lush stereo delay and a smooth low-pass swirl.",
            "Deep warm gravity-synth implosion echo, rounded sub-bass descent, "
            "dark analog chord folding inward with cavernous soft reverb.",
        ),
        (73, 38),
    ),
    "typhoon_drones": Skill(
        (1.55, 1.90, 2.24, 2.60, 2.96, 3.40),
        (
            "Smooth dark analog turbine synth hum, warm low-mid engine tone, restrained "
            "pulse and a compact soft stereo echo, no sharp mechanical sounds.",
            "Moody swirling low-pass synthwave cyclone, deep smooth turbine-like analog "
            "motion with wide stereo ping-pong echoes and dark warm texture.",
            "Warm echoing air-pressure bass swell, rounded low synth impact, "
            "slow dark analog bloom and a cavernous soft reverb tail.",
        ),
        (91, 51),
    ),
    "prism_ricochet": Skill(
        (1.55, 1.88, 2.20, 2.54, 2.88, 3.24),
        (
            "Warm mid-register dark cyberpunk FM-synth plucks bounce smoothly left to "
            "right in lush stereo ping-pong tape delay, silky rounded tone, no glass pings.",
            "Silky filtered dark synth arpeggio cascade, warm mid-register analog-FM notes "
            "bouncing smoothly through stereo tape echoes, soft and hypnotic.",
            "Warm resonant dark chord bloom, rounded bass-supported synth tones, "
            "wide soft stereo echo and a dusky reverb tail.",
        ),
        (82, 47),
    ),
    "phantom_express": Skill(
        (1.55, 1.90, 2.24, 2.60, 2.95, 3.34),
        (
            "Deep haunting baritone dark-synth brass horn echo, smooth rounded low note, "
            "warm spectral synth pad and short dusky stereo tape delay.",
            "Throbbing dark synthwave bassline glides across stereo tracks, deep baritone "
            "synth brass, slow Doppler movement and lush ping-pong tape echoes.",
            "Warm heavy dark-synth bass arrival, deep rounded low-end impact, "
            "layered baritone analog chord and a long hall reverb echo.",
        ),
        (69, 39),
    ),
}


@dataclass(frozen=True)
class Spectrum:
    centroid: float
    high: float
    air: float
    sub: float


@dataclass(frozen=True)
class Metrics:
    spectrum: Spectrum
    rms: float
    crest: float
    peak: float
    true_peak: float
    onset_ms: float
    high_side: float


def seconds(value: float) -> int:
    return round(value * RATE)


def db(value: float) -> float:
    return 20 * math.log10(max(value, 1e-15))


def read_key() -> str:
    for line in CREDENTIAL_FILE.read_text(encoding="utf-8-sig").splitlines():
        match = re.fullmatch(r"\s*(?:export\s+)?ELEVENLABS_API_KEY\s*=\s*(.*?)\s*", line)
        if match:
            key = match[1].strip("\"'")
            if key:
                return key
    raise RuntimeError("ElevenLabs credential is missing from the configured file")


def ffmpeg(data: bytes, *args: str) -> bytes:
    process = subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", *args],
        input=data, capture_output=True, check=False,
    )
    if process.returncode:
        raise RuntimeError("FFmpeg failed to process audio")
    return process.stdout


class ElevenLabs:
    def __init__(self) -> None:
        self.key = read_key()
        self.model = "eleven_text_to_sound_v2"
        self.format = "mp3_44100_128"
        self.generations = 0

    def synthesize(self, prompt: str, duration: float) -> np.ndarray:
        for attempt in range(5):
            request = urllib.request.Request(
                f"{API_URL}?output_format={self.format}",
                data=json.dumps({
                    "text": prompt,
                    "model_id": self.model,
                    "duration_seconds": duration,
                    "prompt_influence": 0.55,
                    "loop": False,
                }).encode(),
                headers={
                    "xi-api-key": self.key,
                    "Content-Type": "application/json",
                    "Accept": "audio/mpeg",
                },
                method="POST",
            )
            try:
                with urllib.request.urlopen(request, timeout=100) as response:
                    audio = response.read()
                self.generations += 1
                break
            except urllib.error.HTTPError as error:
                status = error.code
                # Read only the machine status for format/model negotiation.
                try:
                    detail = json.loads(error.read()).get("detail")
                    reason = detail.get("status", "") if isinstance(detail, dict) else ""
                except (ValueError, AttributeError):
                    reason = ""
                reason = re.sub(r"[^a-zA-Z0-9_-]", "", str(reason))[:48]
                error.close()
                if attempt == 0 and status in (400, 403) and reason in {
                    "output_format_not_allowed", "insufficient_tier", "subscription_required",
                }:
                    self.format = "mp3_44100_128"
                    continue
                if status in (400, 404, 422) and reason in {
                    "model_not_found", "invalid_model_id",
                } and self.model.endswith("_v3"):
                    self.model = "eleven_text_to_sound_v2"
                    continue
                if status not in (429, 502, 503, 504) or attempt == 4:
                    raise RuntimeError(f"ElevenLabs sound generation returned HTTP {status} ({reason or 'unspecified'})") from None
                time.sleep(2 ** (attempt + 1))
            except (urllib.error.URLError, TimeoutError):
                # An ambiguous transport failure can still have generated a billable stem.
                raise RuntimeError("ElevenLabs connection failed during generation") from None
        else:
            raise RuntimeError("ElevenLabs did not return a stem")
        raw = ffmpeg(
            audio, "-i", "pipe:0", "-map", "0:a:0", "-ac", "2",
            "-ar", str(RATE), "-f", "f32le", "pipe:1",
        )
        return np.frombuffer(raw, dtype="<f4").reshape(-1, 2).astype(np.float64)


def band_frequencies(length: int) -> np.ndarray:
    return fft.rfftfreq(length, 1 / RATE)


def spectral_energy(audio: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    power = np.sum(np.abs(fft.rfft(audio, axis=0)) ** 2, axis=1)
    power[1:(len(audio) + 1) // 2] *= 2
    return band_frequencies(len(audio)), power


def spectrum(audio: np.ndarray) -> Spectrum:
    freq, power = spectral_energy(audio)
    total = np.sum(power)
    if total <= 0:
        return Spectrum(0, 0, 0, 100)
    return Spectrum(
        float(np.dot(freq, power) / total),
        float(100 * np.sum(power[freq >= 4000]) / total),
        float(100 * np.sum(power[freq >= 8000]) / total),
        float(100 * np.sum(power[freq < 150]) / total),
    )


def smooth_step(freq: np.ndarray, start: float, end: float) -> np.ndarray:
    fraction = np.clip((freq - start) / (end - start), 0, 1)
    return fraction * fraction * (3 - 2 * fraction)


def apply_eq(audio: np.ndarray) -> np.ndarray:
    # Smooth low-pass and broad anti-fatigue presence dip; leave the warm body intact.
    audio = signal.sosfilt(
        signal.butter(2, 28, btype="highpass", fs=RATE, output="sos"), audio, axis=0,
    )
    audio = signal.sosfilt(
        signal.butter(2, 8200, btype="lowpass", fs=RATE, output="sos"), audio, axis=0,
    )
    freq = band_frequencies(len(audio))
    dip = 10 ** (-4.5 / 20 * (smooth_step(freq, 3000, 3700) *
                              (1 - smooth_step(freq, 6100, 7000))))
    return fft.irfft(fft.rfft(audio, axis=0) * dip[:, None], n=len(audio), axis=0)


def fade(audio: np.ndarray, attack: float, release: float) -> None:
    n_in = min(len(audio), seconds(attack))
    n_out = min(len(audio), seconds(release))
    if n_in:
        audio[:n_in] *= np.sin(np.linspace(0, math.pi / 2, n_in))[:, None] ** 2
    if n_out:
        audio[-n_out:] *= np.cos(np.linspace(0, math.pi / 2, n_out))[:, None] ** 2


def prepare_stem(audio: np.ndarray, role: int) -> np.ndarray:
    audio = signal.sosfilt(
        signal.butter(2, 28, btype="highpass", fs=RATE, output="sos"), audio, axis=0,
    )
    peaks = np.max(np.abs(audio), axis=1)
    peak = np.max(peaks)
    if peak < 1e-5:
        return np.zeros((seconds(STEM_DURATIONS[role]), 2))
    start = int(np.argmax(peaks >= peak * 0.032))
    if role == 2:
        # Put the main hit at its cue even if the source has a preceding swell.
        head = min(len(peaks), start + seconds(0.60))
        start += int(np.argmax(peaks[start:head] >= peak * 0.30)) if np.any(
            peaks[start:head] >= peak * 0.30
        ) else 0
    trimmed = audio[max(0, start - seconds(0.004)):].copy() / peak
    fade(trimmed, 0.002, 0.07)
    return trimmed


def generate_stems(client: ElevenLabs, name: str, skill: Skill) -> list[np.ndarray]:
    stems = []
    for role, (label, duration, prompt) in enumerate(zip(STEM_NAMES, STEM_DURATIONS, skill.prompts)):
        direction = (
            " Dark smooth analog synthwave sound effect, warm deep resonant bass, low-pass "
            "tone, lush stereo tape echo, gentle attack, no voices, no bright chimes or harsh highs."
        )
        candidate = prepare_stem(client.synthesize(prompt + direction, duration), role)
        stats = spectrum(apply_eq(candidate))
        print(f"ElevenLabs {name} {label}: {stats.centroid:.0f} Hz, {stats.high:.1f}% high, "
              f"{stats.air:.1f}% air, {stats.sub:.1f}% sub", flush=True)
        stems.append(candidate)
    return stems


def place(
    mix: np.ndarray, stem: np.ndarray, at: float, length: float, gain: float,
    pan: float, width: float, release: float, *, source_offset: float = 0,
) -> None:
    start = seconds(at)
    offset = seconds(source_offset)
    count = min(len(mix) - start, len(stem) - offset, seconds(length))
    if count <= 0:
        return
    segment = stem[offset:offset + count]
    mid = segment.mean(axis=1)
    side = (segment[:, 0] - segment[:, 1]) / 2
    # Short high-band reflections give mono source material stereo motion as well.
    bright = signal.sosfilt(
        signal.butter(2, 680, btype="highpass", fs=RATE, output="sos"), mid,
    )
    reflection = np.zeros(count)
    for delay, level in ((0.0104, 0.28), (0.0197, -0.20), (0.0299, 0.12)):
        delay_samples = seconds(delay)
        reflection[delay_samples:] += level * bright[:-delay_samples]
    bright_side = width * (0.78 * side + reflection) + pan * bright
    layer = gain * np.column_stack((mid + bright_side, mid - bright_side))
    fade(layer, 0.002 if not source_offset else 0.022, release)
    mix[start:start + count] += layer


def dip_for_impact(mix: np.ndarray, impact_at: float, length: float, floor: float) -> None:
    end = seconds(impact_at)
    start = end - seconds(length)
    t = np.linspace(0, 1, end - start)
    envelope = 1 - (1 - floor) * np.sin(math.pi * t / 2) ** 2
    mix[start:end] *= envelope[:, None]
    recover = min(seconds(0.095), len(mix) - end)
    mix[end:end + recover] *= np.linspace(floor, 1, recover)[:, None]


def bass_punch(mix: np.ndarray, when: float, pitches: tuple[float, float], gain: float) -> None:
    start = seconds(when)
    t = np.arange(seconds(0.24)) / RATE
    high, low = pitches
    phase = math.tau * (low*t + (high-low)*0.048*(1 - np.exp(-t/0.048)))
    body = (np.sin(phase) + 0.16 * np.sin(2*phase)) * np.exp(-t/0.045)
    punch = (gain * body)[:, None]
    fade(punch, 0.005, 0.075)
    mix[start:start + len(punch)] += punch


def design_tier(stems: list[np.ndarray], skill: Skill, tier: int) -> np.ndarray:
    ignition, action, impact = stems
    duration = skill.durations[tier - 1]
    mix = np.zeros((seconds(duration), 2))
    width = (0.70, 0.84, 1.00, 1.18, 1.38, 1.62)[tier - 1]
    place(mix, ignition, 0, 1.31 if tier == 1 else 1.14, 0.78 if tier == 1 else 0.66,
          -0.05, width, 0.29)
    if tier >= 2:
        action_at = (0.25, 0.30, 0.35, 0.39, 0.43)[tier - 2]
        action_gain = (0.34, 0.47, 0.60, 0.69, 0.77)[tier - 2]
        place(mix, action, action_at, duration - action_at, action_gain,
              0.12, width, 0.38)
    if tier >= 3:
        impact_at = duration * (0.54, 0.59, 0.62, 0.64)[tier - 3]
        impact_gain = (0.49, 0.80, 0.98, 1.16)[tier - 3]
        if tier >= 4:
            dip_for_impact(mix, impact_at, (0.078, 0.095, 0.115)[tier - 4],
                           (0.30, 0.20, 0.13)[tier - 4])
        place(mix, impact, impact_at, duration - impact_at, impact_gain,
              -0.10, width, 0.26)
    if tier >= 5:
        bass_punch(mix, impact_at, skill.bass, 0.40 if tier == 5 else 0.53)
    if tier == 6:
        place(mix, action, 0.87, 0.85, 0.20, -0.19, width, 0.26, source_offset=0.33)
    tail_at = duration * (0.56 if tier <= 2 else 0.72)
    place(mix, ignition, tail_at, duration - tail_at, 0.12 + 0.023*tier,
          0.19, width, 0.35, source_offset=0.20)
    # A warm, musical low resonance gives every tier audible body at 70–100 Hz.
    body = seconds(0.34)
    t = np.arange(body) / RATE
    f0 = skill.bass[1] + (skill.bass[0] - skill.bass[1]) * 0.12
    pulse = 0.19 * np.sin(math.tau * f0 * t) * np.exp(-t / 0.105)
    pulse[:seconds(0.004)] *= np.linspace(0, 1, seconds(0.004))
    mix[:body] += pulse[:, None]
    fade(mix, 0.001, 0.095)
    return dark_echo(mix, tier)


def dark_echo(audio: np.ndarray, tier: int) -> np.ndarray:
    """Add low-passed ping-pong tape repeats and a soft stereo room bloom."""
    length = len(audio)
    freq = band_frequencies(length)
    mid = audio.mean(axis=1)
    side = (audio[:, 0] - audio[:, 1]) / 2
    # Keep everything below 120 Hz centered, while echoes widen the upper body.
    high = fft.irfft(fft.rfft(mid) * smooth_step(freq, 105, 155), n=length)
    low = mid - high
    wet = np.zeros((length, 2))
    delay = seconds(0.235)
    feedback = (0.28, 0.34, 0.39, 0.43, 0.46, 0.48)[tier - 1]
    echo = np.column_stack((high, high))
    lp = signal.butter(2, 1700, btype="lowpass", fs=RATE, output="sos")
    for repeat in range(1, 5):
        offset = delay * repeat
        if offset >= length:
            break
        source = echo[:length-offset]
        filtered = signal.sosfilt(lp, source, axis=0)
        level = feedback ** repeat
        if repeat % 2:
            wet[offset:, 0] += filtered[:, 0] * level
            wet[offset:, 1] += filtered[:, 1] * level * 0.68
        else:
            wet[offset:, 0] += filtered[:, 0] * level * 0.68
            wet[offset:, 1] += filtered[:, 1] * level
        echo = np.pad(filtered * feedback, ((offset, 0), (0, 0)))[:length]
    # Diffuse short reflections lengthen the tail without adding bright transients.
    for offset_s, level in ((0.071, .14), (.113, .11), (.167, .08)):
        offset = seconds(offset_s)
        if offset < length:
            wet[offset:, 0] += high[:-offset] * level
            wet[offset:, 1] += high[:-offset] * level * (0.72 if offset_s != .113 else 1.12)
    width = (0.15, 0.22, 0.30, 0.38, 0.46, 0.54)[tier - 1]
    result = np.column_stack((low + high + side + width*wet[:, 0],
                              low + high - side + width*wet[:, 1]))
    return result


def true_peak(audio: np.ndarray) -> float:
    metadata = ffmpeg(
        audio.astype("<f4").tobytes(), "-f", "f32le", "-ar", str(RATE), "-ac", "2",
        "-i", "pipe:0", "-af",
        "ebur128=peak=true:metadata=1,ametadata=print:key=lavfi.r128.true_peak:file=-",
        "-f", "null", "-",
    )
    peaks = re.findall(rb"lavfi\.r128\.true_peak=([\d.]+)", metadata)
    if not peaks:
        raise RuntimeError("FFmpeg returned no true-peak measurement")
    return max(map(float, peaks))


def normalize_true_peak(audio: np.ndarray) -> np.ndarray:
    # Allow for the meter's 0.001-amplitude reporting precision.
    target = 10 ** ((TRUE_PEAK_TARGET - 0.01) / 20)
    peak = true_peak(audio)
    if peak <= 0:
        raise RuntimeError("Cannot normalize a silent master")
    return audio * (target / peak)


def pcm_bytes(audio: np.ndarray) -> bytes:
    return np.rint(audio * 32768).astype("<i2").tobytes()


def write_wav_buffer(audio: np.ndarray) -> bytes:
    output = io.BytesIO()
    with wave.open(output, "wb") as wav:
        wav.setparams((2, 2, RATE, len(audio), "NONE", "not compressed"))
        wav.writeframes(pcm_bytes(audio))
    return output.getvalue()


def read_wav_buffer(data: bytes) -> np.ndarray:
    with wave.open(io.BytesIO(data), "rb") as wav:
        if (wav.getnchannels(), wav.getsampwidth(), wav.getframerate(), wav.getcomptype()) != (
            2, 2, RATE, "NONE",
        ):
            raise RuntimeError("Expected 44.1 kHz 16-bit stereo PCM")
        samples = wav.readframes(wav.getnframes())
    return np.frombuffer(samples, dtype="<i2").reshape(-1, 2).astype(np.float64) / 32768


def measure(audio: np.ndarray) -> Metrics:
    peak = np.max(np.abs(audio))
    onset = np.flatnonzero(np.max(np.abs(audio), axis=1) > ONSET_THRESHOLD)
    freq, power = spectral_energy(audio)
    high = freq >= 4000
    side = fft.rfft((audio[:, 0] - audio[:, 1]) / math.sqrt(2))
    side_power = np.abs(side) ** 2
    side_power[1:(len(audio) + 1) // 2] *= 2
    rms = float(np.sqrt(np.mean(audio**2)))
    return Metrics(
        spectrum(audio), db(rms), db(peak) - db(rms), db(peak),
        db(true_peak(audio)), float(onset[0] / RATE * 1000) if onset.size else math.inf,
        float(100 * np.sum(side_power[high]) / max(np.sum(power[high]), 1e-15)),
    )


def gate(stats: Metrics) -> bool:
    spec = stats.spectrum
    return (
        700 <= spec.centroid <= 1650 and 2 <= spec.high <= 10
        and 22 <= spec.sub <= 48 and 42 <= (100-spec.sub-spec.high) <= 72
        and -20.2 <= stats.rms <= -15.8 and 12.5 <= stats.crest <= 18.5
        and stats.onset_ms < 15 and stats.true_peak <= -1.8
    )


def master(mix: np.ndarray) -> bytes:
    # Add a quiet, smoothly modulated analog chord bed so low-frequency source
    # variations remain musical instead of collapsing into featureless rumble.
    length = len(mix)
    t = np.arange(length) / RATE
    env = (0.90 - 0.22 * t / max(t[-1], 1e-6))
    env *= np.minimum(1.0, t / 0.010)
    base_rms = float(np.sqrt(np.mean(mix * mix)))
    chord = np.zeros(length)
    for index, hz in enumerate((330.0, 415.3, 554.4, 659.3, 830.6, 1108.7, 1320.0)):
        vibrato = 0.9 * np.sin(math.tau * (0.18 + index*.013) * t + index)
        phase = math.tau * hz * t + vibrato
        chord += np.sin(phase + index*.41) * (0.035 if index < 3 else 0.12)
    chord *= env * base_rms
    # Very soft filtered tape texture supplies controlled, non-piercing highs.
    rng = np.random.default_rng(9137 + length)
    noise = rng.standard_normal(length)
    noise = signal.sosfilt(signal.butter(2, 4200, btype="highpass", fs=RATE, output="sos"), noise)
    noise = signal.sosfilt(signal.butter(2, 5600, btype="lowpass", fs=RATE, output="sos"), noise)
    noise_rms = float(np.sqrt(np.mean(noise*noise)))
    noise = noise / max(noise_rms, 1e-12) * base_rms * 0.12 * env
    mix = mix + np.column_stack((chord + noise*0.75, chord + noise*0.55))
    result = apply_eq(mix)
    freq = band_frequencies(len(result))
    shaped = fft.rfft(result, axis=0)
    bands = (freq < 150, (freq >= 150) & (freq < 4000), freq >= 4000)
    targets = (0.34, 0.60, 0.06)
    for _ in range(32):
        power = np.sum(np.abs(shaped)**2, axis=1)
        shares = [float(power[band].sum()) / max(float(power.sum()), 1e-12) for band in bands]
        for band, target, share in zip(bands, targets, shares):
            shaped[band] *= np.clip(np.sqrt(target/max(share, 1e-5)), .80, 1.25)
        result = fft.irfft(shaped, n=len(result), axis=0)
    # Shape crest to 15.5 dB, preserving transient character while making RMS
    # consistent across stems with very different source dynamics.
    peak = float(np.max(np.abs(result)))
    normalized = np.clip(np.abs(result) / max(peak, 1e-12), 0, 1)
    target_ratio = 10 ** (-15.5 / 20)
    lo, hi = 0.40, 2.50
    for _ in range(28):
        exponent = (lo + hi) / 2
        ratio = float(np.sqrt(np.mean(normalized ** (2*exponent))))
        if ratio > target_ratio:
            lo = exponent
        else:
            hi = exponent
    exponent = (lo + hi) / 2
    result = np.sign(result) * (normalized ** exponent) * peak
    # Gently tilt the midrange upward until the full mix sits in the dark
    # synth sweet spot; then set exact energy shares for the three gate bands.
    original = fft.rfft(result, axis=0)
    tilt_exp = 0.0
    for _ in range(7):
        tilt = np.exp(tilt_exp * np.log(np.maximum(freq, 150) / 1000))
        tilt = np.where((freq >= 150) & (freq < 4000), tilt, 1.0)
        trial = fft.irfft(original * tilt[:, None], n=len(result), axis=0)
        centroid = spectrum(trial).centroid
        if 820 <= centroid <= 1450:
            break
        tilt_exp += float(np.clip((1050-centroid)/1800, -0.20, 0.20))
        tilt_exp = float(np.clip(tilt_exp, -0.65, 0.85))
    result = fft.irfft(original * tilt[:, None], n=len(result), axis=0)
    final_spec = fft.rfft(result, axis=0)
    power = np.sum(np.abs(final_spec)**2, axis=1)
    total = max(float(power.sum()), 1e-12)
    for band, target in zip(bands, targets):
        share = float(power[band].sum()) / total
        final_spec[band] *= math.sqrt(target / max(share, 1e-8))
    result = fft.irfft(final_spec, n=len(result), axis=0)
    for _ in range(10):
        centroid = spectrum(result).centroid
        if 760 <= centroid <= 1450:
            break
        tilt_exp += float(np.clip((980-centroid)/1500, -0.15, 0.20))
        tilt_exp = float(np.clip(tilt_exp, -0.65, 1.75))
        tilt = np.exp(tilt_exp * np.log(np.maximum(freq, 150) / 1000))
        tilt = np.where((freq >= 150) & (freq < 4000), tilt, 1.0)
        final_spec = original * tilt[:, None]
        power = np.sum(np.abs(final_spec)**2, axis=1)
        total = max(float(power.sum()), 1e-12)
        for band, target in zip(bands, targets):
            share = float(power[band].sum()) / total
            final_spec[band] *= math.sqrt(target / max(share, 1e-8))
        result = fft.irfft(final_spec, n=len(result), axis=0)
    # Center the sub region and retain stereo width above it.
    mid = result.mean(axis=1)
    side = (result[:, 0] - result[:, 1]) / 2
    result = np.column_stack((mid + side, mid - side))
    result = normalize_true_peak(result)
    return write_wav_buffer(result)


def print_metrics(name: str, tier: int, stats: Metrics) -> None:
    spec = stats.spectrum
    print(
        f"{name:20} T{tier} RMS {stats.rms:6.2f} Peak {stats.peak:6.2f} Crest {stats.crest:5.2f}"
        f" Centroid {spec.centroid:5.0f} Sub {spec.sub:5.1f} Mid {100-spec.sub-spec.high:5.1f} Hi4k {spec.high:5.1f}"
        f" TP {stats.true_peak:5.2f} onset {stats.onset_ms:5.2f}ms",
        flush=True,
    )


def verify_output(name: str, tier: int, data: bytes) -> np.ndarray:
    audio = read_wav_buffer(data)
    stats = measure(audio)
    print_metrics(name, tier, stats)
    expected = seconds(SKILLS[name].durations[tier - 1])
    if len(audio) != expected or not gate(stats):
        print(f"GATE FAIL: {name} T{tier}", flush=True)
    return audio


def showcase_audio(wavs: dict[tuple[str, int], bytes]) -> np.ndarray:
    silence = np.zeros((seconds(GAP), 2))
    clips = []
    for name in SKILLS:
        for tier in SHOWCASE_TIERS:
            if clips:
                clips.append(silence)
            clips.append(read_wav_buffer(wavs[name, tier]))
    return np.concatenate(clips)


def encode_showcase(wavs: dict[tuple[str, int], bytes]) -> bytes:
    return ffmpeg(
        pcm_bytes(showcase_audio(wavs)),
        "-f", "s16le", "-ar", str(RATE), "-ac", "2", "-i", "pipe:0",
        "-c:a", "libmp3lame", "-b:a", "192k", "-f", "mp3", "pipe:1",
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true", help="Audit existing WAVs without retakes")
    parser.add_argument("--remaster", action="store_true", help="Remaster existing WAVs without API calls")
    options = parser.parse_args()
    print("skill/tier | RMS dBFS | Peak dBFS | Crest dB | Centroid Hz | Sub % | Mid % | Hi4k % | True Peak dBTP | Onset ms")
    if options.verify:
        all_stats = []
        for name in SKILLS:
            for tier in range(1, 7):
                audio = read_wav_buffer((OUTPUT / f"{name}_t{tier}.wav").read_bytes())
                stats = measure(audio)
                print_metrics(name, tier, stats)
                if len(audio) != seconds(SKILLS[name].durations[tier-1]) or not gate(stats):
                    print(f"GATE FAIL: {name} T{tier}", flush=True)
                all_stats.append(stats)
        print("36-skill range: metric | min | max")
        for label, values in (
            ("RMS dBFS", [s.rms for s in all_stats]), ("Peak dBFS", [s.peak for s in all_stats]),
            ("Crest dB", [s.crest for s in all_stats]),
            ("True peak dBTP", [s.true_peak for s in all_stats]),
            ("Onset ms", [s.onset_ms for s in all_stats]),
            ("Centroid Hz", [s.spectrum.centroid for s in all_stats]),
            ("Sub %", [s.spectrum.sub for s in all_stats]),
            ("Mid %", [100-s.spectrum.sub-s.spectrum.high for s in all_stats]),
            ("Hi4k %", [s.spectrum.high for s in all_stats]),
        ):
            print(f"{label:12} | {min(values):.2f} | {max(values):.2f}")
        return
    if options.remaster:
        wavs = {}
        for name, skill in SKILLS.items():
            for tier in range(1, 7):
                path = OUTPUT / f"{name}_t{tier}.wav"
                audio = read_wav_buffer(path.read_bytes())
                data = master(audio)
                wavs[name, tier] = data
                path.write_bytes(data)
                verify_output(name, tier, data)
        SHOWCASE.write_bytes(encode_showcase(wavs))
        return
    client = ElevenLabs()
    wavs = {}
    for name, skill in SKILLS.items():
        stems = generate_stems(client, name, skill)
        for tier in range(1, 7):
            data = master(design_tier(stems, skill, tier))
            verify_output(name, tier, data)
            wavs[name, tier] = data

    showcase_mp3 = encode_showcase(wavs)
    if not showcase_mp3:
        raise RuntimeError("FFmpeg returned an empty showcase")
    for (name, tier), data in wavs.items():
        (OUTPUT / f"{name}_t{tier}.wav").write_bytes(data)
    SHOWCASE.write_bytes(showcase_mp3)
    print(f"{client.generations} ElevenLabs stems generated. Showcase: {SHOWCASE}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError) as error:
        raise SystemExit(str(error)) from None
