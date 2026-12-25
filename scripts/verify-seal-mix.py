"""python scripts/verify-seal-mix.py <Windows-export.exe>  (NumPy and SciPy)

Four isolated full-volume casts, stages 0 and 8, tiers III and IV. Uses a
staged charge, stance and sustained load, live Q and music, no speech. Tests
signal presence and headroom, not listening quality, input latency or rapid Q.
"""
import hashlib
import json
import math
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import correlate, resample_poly


ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT / "verify/focused/seal_mix.gd"


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def match(mix, rate, offset, tier):
    # Compare the actual impact, not the shared first few ms of build-up.
    # Search around the audio buffer position at dispatch, allowing for
    # mixer blocks and limiter lookahead. Stereo correlation ignores DC.
    path = ROOT / f"assets/audio/arcane/seal_{tier}.wav"
    with wave.open(str(path), "rb") as source:
        if source.getnchannels() != 2 or source.getsampwidth() != 2:
            raise ValueError("Expected stereo 16-bit reference")
        ref = np.frombuffer(source.readframes(source.getnframes()), "<i2").reshape(-1, 2) / 32768
        ref = resample_poly(ref, rate, source.getframerate(), axis=0)
    start = round(.055 * rate)
    ref = ref[start:round(.39 * rate)]
    ref -= ref.mean(axis=0)
    center = offset + start
    pad = round(.12 * rate)
    window = mix[center-pad:center+pad+len(ref)]
    scores = sum(correlate(window[:, i], ref[:, i], mode="valid", method="fft") for i in range(2))
    best = int(scores.argmax())
    energy = np.sum(ref ** 2)
    captured = np.sum(window[best:best+len(ref)] ** 2)
    return dict(correlation=float(scores[best] / math.sqrt(max(energy * captured, 1e-20))),
                gain=float(scores[best] / energy), alignment_ms=1000 * (best - pad) / rate)


def analyze(folder, event, bus):
    tier = event["tier"]
    rate = int(event["rate"])
    offset = int(event["offsets"][bus])
    path = folder / f'{event["stage"]}-{tier}-{bus}.f32'
    mix = np.fromfile(path, "<f4").reshape(-1, 2).astype(float)
    if not np.isfinite(mix).all() or not rate > 0 or not .7 < offset/rate < 2.5 or not 1.85 < (len(mix)-offset)/rate < 4:
        raise ValueError(f"Incomplete or invalid capture {path}")
    lead = mix[offset-round(.4*rate):offset-round(.05*rate)]
    wanted = match(mix, rate, offset, tier)
    alternate = match(mix, rate, offset, 7-tier)
    peak = np.max(np.abs(resample_poly(mix, 4, 1, axis=0)))
    return dict(**wanted, other_tier_correlation=alternate["correlation"],
                lead_rms=float(np.sqrt(np.mean(lead**2))),
                samples_at_or_over_unity=int(np.count_nonzero(np.abs(mix) >= 1)),
                peak_db_4x=20 * math.log10(max(peak, 1e-12)))


def main(package):
    digest = sha(package)
    (ROOT / "evidence").mkdir(exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="seal-mix-", dir=ROOT / "evidence"))
    print(out, flush=True)
    (out / "seal-request").write_text(digest)
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        exe = Path(tmp) / "Seal.exe"
        shutil.copyfile(package, exe)
        if sha(exe) != digest:
            raise ValueError("Package mismatch")
        (exe.parent / "override.cfg").write_text(
            '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
            f'[autoload]\nProbe="{PROBE.as_posix()}"\n', encoding="utf8")
        subprocess.run([exe, "--headless", "--audio-driver", "Dummy", "--log-file",
                        out / "godot.log", "--", out], cwd=tmp, check=True, timeout=45,
                       creationflags=subprocess.CREATE_NO_WINDOW)
    events = json.loads((out / "casts.json").read_text())
    if ([(e["stage"], e["tier"]) for e in events] != [(0, 3), (0, 4), (8, 3), (8, 4)]
            or "ERROR:" in (out / "godot.log").read_text(encoding="utf8")):
        raise ValueError("Invalid capture set")
    failures = []
    for event in events:
        for bus in ("World", "Master"):
            stats = analyze(out, event, bus)
            event[bus] = stats
            if (stats["lead_rms"] < .003 or stats["correlation"] < .20 or stats["gain"] < .08
                    or stats["correlation"] <= stats["other_tier_correlation"] + .05):
                failures.append([event["stage"], event["tier"], bus, "missing load or weak/wrong seal"])
            # World is floating point upstream of the master limiter.
            if bus == "Master" and (stats["samples_at_or_over_unity"] or stats["peak_db_4x"] > -1):
                failures.append([event["stage"], event["tier"], bus, "insufficient output headroom"])
    summary = dict(package=digest, probe=sha(PROBE), casts=events, failures=failures)
    (out / "summary.json").write_text(json.dumps(summary, indent=2))
    print(json.dumps(summary, indent=2))
    if failures:
        raise SystemExit(1)


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(strict=True))
