"""Export every mockup frame as a 1280x720 PNG with a local headless Chromium (lead runs this).

    python -I docs/interaction-options/render_frames.py <path-to-chrome-or-msedge> [out-dir]

Reads frame-ids.txt, opens <option>.html#<frame-id> (the page then shows only that frame)
and writes <out-dir>/<frame-id>.png. Default out-dir: docs/interaction-options/frames/.
Needs Chromium 105+ for :has(). No network access is used.
"""
from __future__ import annotations

import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    browser = sys.argv[1]
    out = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else HERE / "frames"
    out.mkdir(parents=True, exist_ok=True)
    for line in (HERE / "frame-ids.txt").read_text(encoding="utf-8").split("\n"):
        if not line.strip():
            continue
        target = line.split()[1]
        page, fid = target.split("#")
        url = (HERE / page).as_uri() + "#" + fid
        png = out / f"{fid}.png"
        subprocess.run([browser, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
                        "--disable-extensions", "--allow-file-access-from-files", "--window-size=1280,720",
                        f"--screenshot={png}", url], check=True, capture_output=True)
        print(png)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
