"""Measure speech continuity in an isolated game mix. No playback or network.

python -B scripts/whole-game/voice_windows.py evidence/whole-game/hotel-02
Requires ffmpeg, numpy and scipy. Correlations are diagnostic, not a mix rating.
"""
import json
from pathlib import Path
import subprocess
import sys

import numpy as np
from scipy.signal import correlate

AUDIO = Path(__file__).resolve().parents[2] / "assets/audio"


def inspect(mix, rate, start, ref):
    samples = subprocess.check_output([
        "ffmpeg", "-loglevel", "error", "-i", str(ref), "-ar", str(rate),
        "-ac", "1", "-f", "f32le", "-"])
    voice = np.frombuffer(samples, dtype="<f4")
    if len(voice) > len(mix):
        raise ValueError("clip longer than search region")
    offset = int(np.argmax(correlate(mix, voice, "valid", method="fft")))
    windows = []
    # Use one onset for the utterance. Allow at most 256 samples of drift
    # so a later repeat cannot fill in a missing word.
    step = rate // 4
    for i in range(0, len(voice), step):
        piece = voice[i:i+step]
        if np.max(np.abs(piece)) < .03 or len(piece) < step // 2:
            continue
        area = mix[max(offset+i-256, 0):offset+i+len(piece)+256]
        pos = int(np.argmax(correlate(area, piece, "valid", method="fft")))
        actual = area[pos:pos+len(piece)]
        score = np.dot(piece, actual) / max(1e-10, np.linalg.norm(piece)*np.linalg.norm(actual))
        windows.append([round(i/rate, 3), round(float(score), 3)])
    return dict(clip=ref.stem, onset_s=round(start+offset/rate, 3),
                length_s=round(len(voice)/rate, 3), windows=windows,
                matched=sum(score >= .30 for _, score in windows))


def main(hotel):
    info = json.loads((hotel / "summary.json").read_text())
    folder = hotel / "fresh"
    meta = json.loads((folder / "capture.json").read_text())
    if not (info["realtime"] and info["phases"]["fresh"]["exit"] == 0
            and meta["exported"] and meta["driver"] == "Dummy"
            and not meta["dropped"] and not meta["fault"]):
        raise ValueError("need a complete real-time game recording")
    rate = int(meta["rate"])
    pcm = np.memmap(folder / "master.f32", mode="r", dtype="<f4").reshape(-1, 2)
    if len(pcm) != meta["samples"]:
        raise ValueError("truncated PCM")
    # Use the ending chapter because walk duration varies between builds.
    end = next(row[2] for row in meta["shots"] if row[0] == "09-ending") // rate
    closing = pcm[(end-10)*rate:].mean(axis=1)
    shift = AUDIO / "night_shift"
    clips = [inspect(pcm[:38*rate].mean(axis=1), rate, 0, AUDIO / "narrator/station_unload.mp3"),
             inspect(closing, rate, end-10, shift / "ending.mp3")]
    # Bark choice is random. Only report a candidate supported by at least
    # two voiced windows, never infer that an absent bark was interrupted.
    for path in sorted(shift.glob("bark_*.mp3")):
        result = inspect(closing, rate, end-10, path)
        if sum(score >= .65 for _, score in result["windows"]) >= 2:
            clips.append(result)
    print(json.dumps(dict(sha256=info["sha256"], rate=rate, clips=clips), indent=2))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
