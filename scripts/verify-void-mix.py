"""Compare isolated Windows Tour mixes through the real engine with no device playback."""
from pathlib import Path
import hashlib
import json
import re
import shutil
import subprocess
import sys
import tempfile

import numpy as np

root = Path(__file__).resolve().parents[1]
source = Path(sys.argv[1]).resolve(strict=True)
probe = root / "verify/focused/void_soak.gd"
out = Path(tempfile.mkdtemp(prefix="void-soak-", dir=root / "evidence"))
print(out, flush=True)
digest = hashlib.sha256(source.read_bytes()).hexdigest()
(out / "soak-request").write_text(digest)
with tempfile.TemporaryDirectory(dir=out) as tmp:
    exe = Path(tmp) / "Soak.exe"
    shutil.copyfile(source, exe)
    if hashlib.sha256(exe.read_bytes()).hexdigest() != digest:
        raise ValueError("copy mismatch")
    (exe.parent / "override.cfg").write_text(
        '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
        f'[autoload]\nProbe="{probe.as_posix()}"\n', encoding="utf8")
    subprocess.run([exe, "--headless", "--audio-driver", "Dummy", "--log-file",
                    out / "godot.log", "--", out], cwd=tmp, timeout=90, check=True,
                   creationflags=subprocess.CREATE_NO_WINDOW)
rate, events = json.loads((out / "events.json").read_text())
rate = int(rate)
log = (out / "godot.log").read_text(encoding="utf8")
if len(events) != 3600 or log.count("discarded 0") != 4 or "ERROR:" in log:
    raise ValueError("invalid capture")
summary = dict(sha256=digest, rate=rate, probe=hashlib.sha256(probe.read_bytes()).hexdigest(),
               shocks=sum(e[4] for e in events), speech_ticks=sum(e[2] for e in events))
for bus in ["Master", "World", "Music", "Voice"]:
    file = out / (bus + ".f32")
    data = np.fromfile(file, dtype="<f4").reshape(-1, 2)
    if not np.isfinite(data).all() or not 58 < len(data)/rate < 62 or not np.any(data):
        raise ValueError(bus + " missing audio")
    summary[bus] = dict(seconds=len(data)/rate, peak=float(np.max(np.abs(data))),
                        clipped=int(np.count_nonzero(np.abs(data) >= 1)))
meter = subprocess.run(["ffmpeg", "-hide_banner", "-f", "f32le", "-ar", str(rate),
                        "-ac", "2", "-i", out / "Master.f32", "-af", "ebur128=peak=true",
                        "-f", "null", "-"], capture_output=True, timeout=20, check=True)
stats = meter.stderr.decode(errors="replace").split("Summary:")[-1]
summary["LUFS"] = float(re.search(r"I:\s+([-.0-9]+)", stats)[1])
summary["dBTP"] = float(re.search(r"Peak:\s+([-.0-9]+)", stats)[1])
(out / "summary.json").write_text(json.dumps(summary, indent=2))
print(summary)
if summary["dBTP"] > -1.0 or summary["Master"]["clipped"] or summary["shocks"] != 10 or not summary["speech_ticks"]:
    raise SystemExit("failed soak")
