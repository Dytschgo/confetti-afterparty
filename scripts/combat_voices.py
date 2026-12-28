"""Prepare the Proprietor recording list and master chosen ElevenLabs v4 MP3 takes.

    python scripts/combat_voices.py
    python scripts/combat_voices.py --takes DIR

The first command emits the ElevenLabs speech arguments for each missing line.
After recording, put one selected take per cue in DIR as <cue>.mp3. The second
command checks and installs those takes. Neither command spends credits.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

from generate_new_voices_elevenlabs import PROVENANCE, ROOT, normalize_two_pass

SCRIPT = ROOT / "game/factory/boss/combat_dialogue.json"
AUDIO = ROOT / "assets/audio"
# Original Nick and David catalog voices. The Proprietor is Medraut,
# Theatrical Villain & Sardonic Sovereign from the ElevenLabs voice library.
CAST = {
    "nick": ("Cleaner", "night_shift", PROVENANCE["Cleaner (Nick)"]["voice_id"]),
    "desk": ("Narrator", "narrator", PROVENANCE["Narrator (David)"]["voice_id"]),
    "boss": ("Proprietor", "proprietor", "dG7SBJDxDoZkQUrwvqrD"),
}
DIRECTION = {
    "boss_arrival": "deep, cold courtesy",
    "boss_wings": "rising theatrical menace",
    "boss_kneel": "strained, indignant",
    "boss_fall": "softly, with disdain",
    "nick_dodge": "breathless, understated",
    "nick_plate": "low, dry satisfaction",
    "nick_return": "weary, deadpan",
    "nick_critical": "gruff, restrained",
    "desk_dodge": "warm, quietly impressed",
    "desk_plate": "amused, measured",
    "desk_rise": "awed, matter of fact",
    "desk_return": "quietly delighted",
}
# The ten existing boss cues measure between -19.7 and -19.3 LUFS.
TARGET_LUFS = -19.4


def recording_list(output: Path) -> dict:
    lines = json.loads(SCRIPT.read_text(encoding="utf-8-sig"))
    if lines.keys() != DIRECTION.keys():
        raise ValueError(f"Unexpected or missing cues: {lines.keys() ^ DIRECTION.keys()}")
    jobs = {}
    for cue, line in lines.items():
        speaker, folder, voice = CAST[cue.split("_")[0]]
        if line["speaker"] != speaker or not line["text"].strip():
            raise ValueError(f"Invalid dialogue for {cue}")
        dest = output / folder / f"{cue}.mp3"
        if not dest.exists():
            jobs[cue] = {
                "file": dest.relative_to(output).as_posix(),
                "speech": {
                    "voice_id": voice,
                    "model_id": "eleven_v4",
                    "prompt": f"[{DIRECTION[cue]}] {line['text']}",
                },
            }
    return jobs


def master(takes: Path, output: Path) -> None:
    jobs = recording_list(output)
    ffmpeg, probe = shutil.which("ffmpeg"), shutil.which("ffprobe")
    if not ffmpeg or not probe:
        raise RuntimeError("Install FFmpeg and FFprobe first")
    missing = [cue for cue in jobs if not (takes / f"{cue}.mp3").is_file()]
    if missing:
        raise FileNotFoundError(f"Missing takes: {', '.join(missing)}")
    with tempfile.TemporaryDirectory() as tmp:
        for cue in jobs:
            src = takes / f"{cue}.mp3"
            clip = Path(tmp) / src.name
            normalize_two_pass(ffmpeg, src, clip, TARGET_LUFS)
            raw = subprocess.check_output([
                probe, "-v", "error", "-select_streams", "a:0", "-show_streams",
                "-of", "json", str(clip),
            ])
            info = json.loads(raw)["streams"][0]
            if (info["codec_name"], info["channels"], info["sample_rate"]) != ("mp3", 1, "44100"):
                raise ValueError(f"Invalid battle clip format for {cue}")
            duration = float(info["duration"])
            if not 0.4 <= duration <= 8:
                raise ValueError(f"Check dialogue length for {cue}: {duration:.2f} s")
            print(f"{cue:<16} {duration:.2f} s")
        # Validate the entire set before installing anything in the game.
        for cue, job in jobs.items():
            dest = output / job["file"]
            dest.parent.mkdir(parents=True, exist_ok=True)
            with (Path(tmp) / dest.name).open("rb") as src, dest.open("xb") as target:
                shutil.copyfileobj(src, target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--takes", type=Path, help="Folder of selected ElevenLabs v4 MP3 takes")
    args = parser.parse_args()
    if args.takes:
        master(args.takes, AUDIO)
    else:
        print(json.dumps(recording_list(AUDIO), indent=2, ensure_ascii=False))
