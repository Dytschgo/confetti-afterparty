#!/usr/bin/env python3
"""Generate the optional Collection 06 voice banks from the supplied JSON scripts.

Uses ElevenLabs eleven_v4 with the original hotel provenance directions so Nick
keeps his low, weary, murmuring night-shift delivery and David keeps his quiet
British documentary narration. Pass --force to regenerate all 144 Wave 7 MP3s.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import random
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INPUTS = (ROOT / "assets/audio/voice_scripts_neon.json", ROOT / "assets/audio/voice_scripts_muse.json")
API_ROOT = "https://api.elevenlabs.io/v1"
WORKERS = 4
MODEL_ID = "eleven_v4"

# Exact provenance catalog voices (see assets/audio/night_shift/PROVENANCE.md & narrator/PROVENANCE.md).
PROVENANCE = {
    "Cleaner (Nick)": {"voice_id": "i7oCeRHIZbW2A6cmVWY9", "model_id": MODEL_ID, "target_lufs": -20.5},
    "Narrator (David)": {"voice_id": "jvcMcno3QtjOzGtfpjoI", "model_id": MODEL_ID, "target_lufs": -20.0},
}

GROUP_DIRECTIONS = {
    "cleaner_general_annoyed": "[dry, low, restrained, weary, deadpan]",
    "cleaner_room_lines": "[dry, low, restrained, weary, deadpan]",
    "cleaner_minigame_happy": "[dry, low, quietly amused, understated]",
    "cleaner_room_cleared": "[dry, low, tired relief, deadpan]",
    "narrator_lines": "[quiet delight, dry humour, measured]",
    "narrator_general": "[quiet delight, dry humour, measured]",
}

# Pre-Wave-7 core files that must never be touched by this generator.
PROTECTED_IDS = {
    "start", "dance", "vacuum", "skate", "remote", "fan", "ending",
    "bark_shoes", "bark_foil", "bark_more", "bark_invoice", "bark_glitter", "bark_moving",
    "bark_confetti_tip", "bark_cheap_gin", "bark_champagne", "bark_touch_up",
    "bark_overtime", "bark_sparkle",
    "hand_pickup", "station_unload", "buy_vacuum", "vacuum_sweep", "dance_aside",
}


def api(method: str, path: str, key: str, payload: dict | None = None):
    body = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(
        API_ROOT + path,
        data=body,
        method=method,
        headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=90) as response:
        return response.read()


def norm_text(value: str) -> str:
    return " ".join(value.lower().replace("’", "'").split())


def field(obj, *names, default=None):
    for name in names:
        if isinstance(obj, dict) and obj.get(name) is not None:
            return obj[name]
    return default


def find_previous(history: dict, voices: dict) -> dict[str, dict]:
    voice_names = {v.get("voice_id"): v.get("name", "") for v in voices.get("voices", [])}
    clips = history.get("history", [])
    targets = {
        "Cleaner (Nick)": ["Snow indoors. Only it's paper.", "Of course he can fly."],
        "Narrator (David)": ["Observe. The cleaner has won a game.", "At last, the man who makes the mess."],
    }
    matches: dict[str, dict] = {}
    for character, examples in targets.items():
        for clip in clips:
            text = str(field(clip, "text", "text_input", "input", default=""))
            if not any(norm_text(example) in norm_text(text) or norm_text(text) in norm_text(example) for example in examples):
                continue
            history_item = field(clip, "history_item", default={}) or {}
            voice_id = field(clip, "voice_id", default=field(history_item, "voice_id"))
            model_id = field(clip, "model_id", default=field(history_item, "model_id"))
            if voice_id and model_id:
                matches[character] = {"voice_id": voice_id, "model_id": model_id,
                                      "voice_name": voice_names.get(voice_id, "unknown")}
                break
    return matches


def scripts() -> list[dict]:
    # The collection worktree may not yet have the Muse source copied into it;
    # the original project is the read-only source of record in that case.
    sources = list(INPUTS)
    if not sources[1].is_file():
        sibling_source = ROOT.parent / "confetti-afterparty/assets/audio/voice_scripts_muse.json"
        if sibling_source.is_file():
            sources[1] = sibling_source
    missing = [str(path) for path in sources if not path.is_file()]
    if missing:
        raise RuntimeError("Missing required voice script(s): " + ", ".join(missing))
    lines = []
    for source in sources:
        data = json.loads(source.read_text(encoding="utf-8"))
        for group in ("cleaner_general_annoyed", "cleaner_room_lines", "cleaner_minigame_happy",
                      "cleaner_room_cleared", "narrator_lines", "narrator_general"):
            value = data.get(group, [])
            if isinstance(value, dict):
                for room_lines in value.values():
                    for line in room_lines:
                        lines.append((source.name, group, line))
            elif isinstance(value, list):
                for line in value:
                    lines.append((source.name, group, line))
    ids = [line[2].get("id", "") for line in lines]
    if len(lines) != 144 or len(set(ids)) != 144:
        raise RuntimeError(f"Expected 144 unique lines across both scripts; found {len(lines)} lines / {len(set(ids))} unique IDs")
    return [{"source": source, "group": group, **line} for source, group, line in lines]


def prompt_text(line: dict, is_narrator: bool) -> str:
    text = str(line["text"]).strip()
    if not is_narrator:
        # Soften exclamation points in TTS prompt only (JSON subtitles stay untouched)
        # so Nick keeps his dry, low, murmuring delivery instead of shouting.
        text = text.replace("!", ".")
    direction = GROUP_DIRECTIONS.get(
        line.get("group", ""),
        "[quiet delight, dry humour, measured]" if is_narrator else "[dry, low, restrained, weary, deadpan]",
    )
    return f"{direction} {text}"


def normalize_two_pass(ffmpeg: str, src: Path, dst: Path, target_lufs: float) -> None:
    pass1 = subprocess.run(
        [ffmpeg, "-hide_banner", "-i", str(src), "-af", f"loudnorm=I={target_lufs}:TP=-2.5:LRA=7:print_format=json", "-f", "null", "-"],
        check=True,
        capture_output=True,
        text=True,
    )
    match = re.search(r'\{[^{}]*"input_i"[^{}]*\}', pass1.stderr, re.S)
    if match:
        stats = json.loads(match.group(0))
        af = (
            f"loudnorm=I={target_lufs}:TP=-2.5:LRA=7"
            f":measured_I={stats['input_i']}:measured_TP={stats['input_tp']}"
            f":measured_LRA={stats['input_lra']}:measured_thresh={stats['input_thresh']}"
            f":offset={stats['target_offset']}:linear=true"
        )
    else:
        af = f"loudnorm=I={target_lufs}:TP=-2.5:LRA=7"
    subprocess.run(
        [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-i", str(src), "-af", af, "-ac", "1", "-ar", "44100", "-b:a", "128k", str(dst)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )


def generate_one(line: dict, speakers: dict[str, dict], key: str, ffmpeg: str, force: bool = False) -> tuple[str, str]:
    line_id = str(line["id"])
    if line_id in PROTECTED_IDS:
        raise RuntimeError(f"Refusing to overwrite protected core voice line: {line_id}")
    is_narrator = line_id.startswith("nar_")
    character = "Narrator (David)" if is_narrator else "Cleaner (Nick)"
    voice = speakers[character]
    out_dir = ROOT / ("assets/audio/narrator" if is_narrator else "assets/audio/night_shift")
    target = out_dir / f"{line_id}.mp3"
    if not force and target.is_file() and target.stat().st_size > 0:
        return line_id, "skipped"
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_raw = target.with_suffix(".raw.mp3")
    tmp_norm = target.with_suffix(".normalized.mp3")
    payload = {
        "text": prompt_text(line, is_narrator),
        "model_id": MODEL_ID,
        "voice_settings": {"stability": 0.5},
    }
    endpoint = "/text-to-speech/" + urllib.parse.quote(str(voice["voice_id"]), safe="") + "?output_format=mp3_44100_128"
    for attempt in range(8):
        try:
            audio = api("POST", endpoint, key, payload)
            tmp_raw.write_bytes(audio)
            break
        except urllib.error.HTTPError as exc:
            if exc.code == 429 and attempt < 7:
                time.sleep(min(60.0, 2.0 ** attempt) + random.random())
                continue
            detail = exc.read().decode("utf-8", errors="replace")[:500]
            raise RuntimeError(f"{line_id}: ElevenLabs HTTP {exc.code}: {detail}") from exc
        except (urllib.error.URLError, TimeoutError):
            if attempt == 7:
                raise
            time.sleep(min(30.0, 2.0 ** attempt) + random.random())
    normalize_two_pass(ffmpeg, tmp_raw, tmp_norm, float(voice["target_lufs"]))
    os.replace(tmp_norm, target)
    tmp_raw.unlink(missing_ok=True)
    return line_id, "generated"


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Collection 06 ElevenLabs eleven_v4 voice lines.")
    parser.add_argument("--force", action="store_true", help="Regenerate all 144 Wave 7 MP3 files.")
    parser.add_argument("--cleaner-only", action="store_true", help="Only process Cleaner (Nick) lines.")
    args = parser.parse_args()

    key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not key:
        print("ELEVENLABS_API_KEY is not set", file=sys.stderr)
        return 2
    try:
        lines = scripts()
        if args.cleaner_only:
            lines = [line for line in lines if not str(line["id"]).startswith("nar_")]
        ffmpeg = shutil.which("ffmpeg")
        ffprobe = shutil.which("ffprobe")
        if not ffmpeg or not ffprobe:
            raise RuntimeError("ffmpeg and ffprobe must be available on PATH")
        speakers = {character: dict(prov) for character, prov in PROVENANCE.items()}
        for character, matched in speakers.items():
            print(f"{character}: voice_id={matched['voice_id']} model_id={matched['model_id']} target_lufs={matched['target_lufs']}")
        generated = skipped = 0
        with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as pool:
            futures = [pool.submit(generate_one, line, speakers, key, ffmpeg, args.force) for line in lines]
            for future in concurrent.futures.as_completed(futures):
                _id, result = future.result()
                generated += result == "generated"
                skipped += result == "skipped"
                if (generated + skipped) % 20 == 0 or (generated + skipped) == len(lines):
                    print(f"progress: {generated + skipped}/{len(lines)} (generated={generated}, skipped={skipped})")
        expected = [(ROOT / ("assets/audio/narrator" if line["id"].startswith("nar_") else "assets/audio/night_shift") / f"{line['id']}.mp3") for line in lines]
        invalid = []
        for path in expected:
            if not path.is_file() or not path.stat().st_size:
                invalid.append(f"{path.name}: missing/empty")
                continue
            probe = subprocess.run([ffprobe, "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=codec_name,sample_rate,channels", "-of", "json", str(path)],
                                   check=True, capture_output=True, text=True)
            streams = json.loads(probe.stdout).get("streams", [])
            if not streams or streams[0].get("codec_name") != "mp3" or streams[0].get("sample_rate") != "44100" or streams[0].get("channels") not in (1, 2):
                invalid.append(f"{path.name}: invalid MP3 metadata {streams}")
        print(f"Generated {generated}; skipped existing {skipped}; verified {len(expected) - len(invalid)}/{len(expected)} MP3s")
        if invalid:
            print("\n".join(invalid), file=sys.stderr)
            return 1
        return 0
    except Exception as exc:
        print(str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
