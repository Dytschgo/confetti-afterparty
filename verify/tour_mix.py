"""Analyse the six float buses saved by tour_mix.gd. No playback or networking."""
import argparse
import json
from pathlib import Path
import subprocess
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
LOOPS = ("room_music/lobby.ogg", "room_music/dance.ogg", "foley/vac_idle.wav",
         "foley/vac_loaded.wav", "foley/room_tone.wav")


def db(peak):
    return round(float(20 * np.log10(max(float(peak), 1e-12))), 3)


def decode(arguments):
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-nostdin", *arguments, "-ac", "2", "-f", "f32le", "pipe:1"],
        timeout=10)
    pcm = np.frombuffer(raw, "<f4").reshape(-1, 2)
    if not len(pcm) or not np.isfinite(pcm).all():
        raise ValueError("Missing or invalid FFmpeg waveform")
    return pcm


def analyse(folder):
    meta = json.loads((folder / "capture.json").read_text(encoding="utf-8"))
    rate = meta["sample_rate"]
    issues = []
    balance = []
    data = {}
    report = {"sample_rate": rate, "buses": {}, "voice": {}, "loops": {},
              "failures": issues, "balance_warnings": balance}
    for name in ("Master", "Music", "Voice", "World", "Ambience", "UI"):
        pcm = np.fromfile(folder / (name + ".f32"), "<f4").reshape(-1, 2)
        if len(pcm) != meta["frames"][name] or len(pcm) < rate * 17 or not np.isfinite(pcm).all():
            raise ValueError(f"Missing or invalid {name} samples")
        data[name] = pcm
        peak = np.abs(pcm).max()
        report["buses"][name] = {"peak_dbfs": db(peak), "rms_dbfs": db(np.sqrt(np.mean(pcm**2)))}
        if peak <= 0.0001 or peak >= 1:
            issues.append(f"{name} silent or clipped")
    mix = data["Master"]
    residual = abs(mix - sum(data[k] for k in data if k != "Master")).max()
    report["reconstruction_error"] = float(residual)
    if residual > 1e-5:
        issues.append("Master does not equal the five stems")
    report["clipped_samples"] = int((abs(mix) >= 1).sum())
    interpolated = decode(["-f", "f32le", "-ar", str(rate), "-ac", "2", "-i",
                           str(folder / "Master.f32"), "-ar", str(rate * 4)])
    oversampled = abs(interpolated).max()
    report["oversampled_peak_dbfs"] = db(oversampled)
    if oversampled >= 1:
        issues.append("4x reconstructed master reaches full scale")
    for cue in ("ui_click", "shop_vac_buy", "door_open", "door_latch", "door_close", "vac_start",
                "vac_idle", "vac_loaded", "vac_paper", "vac_stop", "fan", "money", "room_tone"):
        if cue not in meta["cues"]:
            issues.append("No dispatch for " + cue)
    gains = meta["gains_db"]
    duck = [round(a-b, 3) for a,b in zip(gains["ducked"], gains["normal"])]
    report["duck_db"] = dict(zip(("music","loaded_vacuum"), duck))
    if not (-15 <= duck[0] <= -13 and -9 <= duck[1] <= -6):
        issues.append("Dialogue duck outside expected range")
    for label, start, end in (("narrator_vacuum","narrator","stop"),("cleaner_fan_stress","cleaner","cash")):
        segment = slice(round(rate * meta["events"][start]), round(rate * meta["events"][end]))
        block = round(rate * .05)
        def energy(audio):
            samples = audio[segment]
            return (samples[:len(samples)//block*block].reshape(-1,block*2)**2).mean(1)
        voice = energy(data["Voice"])
        background = energy(mix-data["Voice"])
        active = voice > voice.max()*.01
        if active.sum()*block < .5*rate or voice.max() < 1e-7:
            raise ValueError("Missing voice in " + label)
        v = db(np.sqrt(voice[active].mean()))
        b = db(np.sqrt(background[active].mean()))
        report["voice"][label] = {"active_voice_rms_dbfs": v, "other_rms_dbfs": b,
                                  "margin_db": round(v-b,3), "blocks": int(active.sum())}
        if v-b < 3:
            balance.append(f"{label} speech less than 3 dB above the mix bed")
    for asset in LOOPS:
        audio = decode(["-i", str(ROOT/"assets/audio"/asset)])
        jump = abs(audio[0]-audio[-1]).max()
        reference = np.percentile(abs(np.diff(audio,axis=0)),99)
        report["loops"][asset] = {"boundary_step_dbfs":db(jump), "interior_p99_step_dbfs":db(reference)}
        if jump > reference:
            issues.append("Unusual loop step " + asset)
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--require-balance", action="store_true", help="Fail on a low speech margin too")
    args = parser.parse_args()
    result = analyse(args.folder)
    text = json.dumps(result, indent=2)
    print(text)
    (args.folder/"mix.json").write_text(text+"\n", encoding="utf-8")
    sys.exit(1 if result["failures"] or (args.require_balance and result["balance_warnings"]) else 0)
