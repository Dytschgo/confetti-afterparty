"""Capture the same earned hotel ending twice, using separate disposable settings."""
import argparse
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import tempfile
import uuid

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
HAND = runpy.run_path(str(ROOT / "scripts/whole-game/handoff.py"))
WIN, TOUR, READ = HAND["win"], HAND["tour"], HAND["read"]
SHOTS = ["01-title", "02-settings", "03-selected-preset", "04-continue",
         "05-after-hours", "06-pause", "07-pause-settings", "08-dance-incomplete",
         "09-lobby-pair", "10-dance-restored", "11-focus-restored", "12-keyboard-album",
         "13-resumed", "13b-new-game-cancel", "14-reopened-pair"]
PRINTS = {"room-0-before.png", "room-0-after.png", "room-1-before.png"}


def save(directory):
    rows = []
    for i in range(2):
        digest, body = (directory / f"shift-{i}.save").read_bytes().split(b"\n", 1)
        if hashlib.sha256(body).hexdigest() != digest.strip().decode().lower():
            raise ValueError("bad checkpoint")
        rows.append(json.loads(body))
    return max(rows, key=lambda row: row["revision"])


def verify(out, before, receipt, low, video):
    log = (out / "godot.log").read_text(encoding="utf-8", errors="replace")
    if "HOTEL UI PASS" not in log or "ERROR:" in log or "HOTEL UI FAILED" in log:
        raise RuntimeError("inspect godot.log")
    checks = READ(out / "hotel-ui.json")
    cap = READ(out / "capture.json")
    if cap["dropped"] or cap["fault"] or cap["driver"]!="Dummy" or not cap["exported"]:
        raise RuntimeError("capture failed")
    if [i[0] for i in cap["shots"]] != SHOTS or [s["label"] for s in checks["steps"]] != SHOTS:
        raise RuntimeError("missing UI chapter")
    cancel = checks["steps"][-2]
    if not checks["new_game_cancelled"] or (cancel["mode"],cancel["focus"]) != ("confirm_new","CancelButton"):
        raise RuntimeError("missing non-destructive New Game cancel")
    if checks["low"] != low or not checks["reload"] or any(s["preset_low"]!=low for s in checks["steps"][2:]):
        raise RuntimeError("wrong graphics preset or no reload")
    if checks["dance_left"] <= 0 or checks["pause_W_ticks"]!=20:
        raise RuntimeError("invalid photo or pause proof")
    for label in SHOTS:
        with (out / f"{label}.png").open("rb") as image:
            header = image.read(24)
        if header[:8]!=b"\x89PNG\r\n\x1a\n" or tuple(int.from_bytes(header[i:i+4],"big") for i in (16,20))!=(1280,720):
            raise RuntimeError(f"unexpected image {label}")
    after = save(out / "shift")
    for key in ("seed","room","bank_recipe","masks","cash","bag","pending","position","aim",
                "levels","relic","remote","fan","ending","cleared"):
        if before.get(key)!=after.get(key):
            raise RuntimeError(f"unexpected gameplay mutation {key}")
    if after["revision"]<=before["revision"] or after["settings"]["low_graphics"]!=low:
        raise RuntimeError("settings checkpoint did not advance")
    for key, value in before["settings"].items():
        expected = low if key=="low_graphics" else checks["sensitivity"] if key=="sensitivity" else value
        if abs(after["settings"][key]-expected)>0.00001:
            raise RuntimeError(f"unexpected setting {key}")
    if any(WIN.sha(out/"shift"/k)!=receipt["copies"][k] for k in PRINTS) or (out/"shift/room-1-after.png").exists():
        raise RuntimeError("album artifacts changed")
    if len(cap["frames"])<30 or cap["samples"]<=0 or (out/"master.f32").stat().st_size!=cap["samples"]*8:
        raise RuntimeError("incomplete movie source")
    with (out/"master.f32").open("rb") as audio:
        if not any(chunk.strip(b"\0") for chunk in iter(lambda:audio.read(65536),b"")):
            raise RuntimeError("muted driver produced no mix")
    data = dict(rate=cap["rate"], samples=cap["samples"], frame_samples=[row[1] for row in cap["frames"]],
                chapters=[dict(name=name, sample=sample) for name, _, sample in cap["shots"]])
    receipt.update(checks, chapters=data["chapters"], frames=len(cap["frames"]), seconds=cap["samples"]/cap["rate"],
                   revision_before=before["revision"], revision_after=after["revision"])
    if video:
        TOUR["encode"](out,data)
        (out/"grand-tour.mp4").rename(out/"hotel-ui.mp4")


def record(out, exe, digest, source, low, video):
    (out/"frames").mkdir(parents=True)
    copies = HAND["copy_ending"](source/"walk-save",out)
    if {k for k in copies if k.endswith(".png")} != PRINTS or len({copies[k] for k in PRINTS})!=3:
        raise ValueError("requires three distinct earned room photos")
    before=save(out/"shift")
    receipt=dict(source=str(source),sha256=digest,copies=copies,low=low,foreground_samples=0,
                 private_desktop=True,passed=False,resolution=[1280,720])
    (out/"observer.json").write_text(json.dumps(dict(fps=15,shots=SHOTS)),encoding="utf-8")
    try:
        with tempfile.TemporaryDirectory(prefix="HotelUI-") as tmp:
            cwd=Path(tmp)
            shutil.copyfile(exe,cwd/"Test.exe")
            if WIN.sha(cwd/"Test.exe")!=digest:
                raise RuntimeError("copied executable mismatch")
            # Follow handoff.py. Never pass --walk, which starts the built-in route.
            observer=HAND["observer"].replace("var cfg: Dictionary =",
                "folder = OS.get_cmdline_user_args()[0]\n\twalk = folder\n\tvar cfg: Dictionary =")
            observer=observer.replace('"%06d.jpg"','"frames/%05d.jpg"')
            recorder,probe=cwd/"observer.gd",cwd/"hotel_ui.gd"
            recorder.write_text(observer,encoding="utf-8")
            shutil.copyfile(HERE/"hotel-ui.gd.txt",probe)
            receipt.update(observer=WIN.sha(recorder),probe=WIN.sha(probe))
            (cwd/"override.cfg").write_text(
                f'[autoload]\nHotelObserver="{recorder.as_posix()}"\nHotelUIProbe="{probe.as_posix()}"\n'
                '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n',encoding="utf-8")
            TOUR["capture"](cwd,out,low,receipt)
            if WIN.sha(cwd/"Test.exe")!=digest:
                raise RuntimeError("package copy changed")
        verify(out,before,receipt,low,video)
        receipt["passed"]=True
    finally:
        intact=WIN.sha(exe)==digest and all(WIN.sha(source/"walk-save"/k)==h for k,h in copies.items())
        receipt["source_unchanged"]=intact
        receipt["passed"]=receipt["passed"] and intact
        (out/"receipt.json").write_text(json.dumps(receipt,indent=2),encoding="utf-8")
        if not intact:
            raise RuntimeError("source evidence changed")
    print("PASS",out,receipt["seconds"],flush=True)
    return receipt


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--hotel",type=Path,required=True)
    parser.add_argument("--out",type=Path,help="New folder under evidence/whole-game")
    parser.add_argument("--package",type=Path)
    parser.add_argument("--sha256",required=True)
    parser.add_argument("--video",action="store_true")
    parser.add_argument("--preset",choices=("normal","low","both"),default="both")
    args=parser.parse_args()
    source=args.hotel.resolve(strict=True)
    if source.parent!=HAND["base"].resolve() or (source/"walk-save").resolve()!=source/"walk-save":
        parser.error("only a private hotel evidence directory under evidence/whole-game")
    info=READ(source/"summary.json")
    exe=(args.package or Path(info["package"])).resolve(strict=True)
    digest=WIN.sha(exe)
    if digest!=args.sha256.upper() or digest!=info["sha256"]:
        parser.error("sha256, package and hotel receipt must match")
    for name in ("fresh","reopen"):
        phase=info["phases"].get(name)
        if not phase or phase["sha256"]!=digest or phase["exit"]!=0 or not phase["private_desktop"] or not phase["clip_same"] or phase["save"]!="walk-save" or READ(source/"walk"/(name+"-result.json"))["status"]!="pass":
            parser.error("requires successful private hotel fresh and reopen phases")
    if shutil.disk_usage(HERE).free<3*1024**3:
        parser.error("need at least 3 GiB available")
    root=args.out.resolve() if args.out else source.parent/("hotel-ui-"+uuid.uuid4().hex[:12])
    if root.parent != source.parent or root.exists():
        parser.error("Provide a fresh output under evidence/whole-game")
    root.mkdir()
    print(root,flush=True)
    results={}
    for preset in (["normal","low"] if args.preset=="both" else [args.preset]):
        results[preset]=record(root/preset,exe,digest,source,preset=="low",args.video)
        (root/"summary.json").write_text(json.dumps(results,indent=2),encoding="utf-8")


if __name__=="__main__":
    main()
