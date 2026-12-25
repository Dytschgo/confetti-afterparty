"""Prepare one same-executable review guide and verify movie parts, offline."""
import argparse, hashlib, json, os, runpy, subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
HERE=ROOT/"evidence/whole-game"
def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))
def ffprobe(path):
    r = json.loads(subprocess.check_output(["ffprobe","-v","error","-of","json","-show_streams",str(path)],timeout=60))
    return {s["codec_type"]:s for s in r["streams"]}
def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest().upper()
def access(movie, clip):
    total = movie.stat().st_size
    if total < 95000000: return []
    folder = movie.parent
    parts = list(sorted(folder.glob("part-*.mp4")))
    if not parts:
        span = max(5,int(clip["video_s"]*38e6/total))
        subprocess.run(["ffmpeg","-v","error","-nostdin","-n","-i",str(movie),"-map","0:v","-map","0:a",
                        "-map_chapters","-1","-c","copy","-f","segment","-segment_time",str(span),"-reset_timestamps","1",
                        str(folder/"part-%02d.mp4")],check=True, timeout=180)
        parts = list(sorted(folder.glob("part-*.mp4")))
    rows=[]
    count=0
    for part in parts:
        data=ffprobe(part)
        if "audio" not in data or part.stat().st_size>=100000000:raise ValueError(part)
        stream=data["video"]
        rows.append(dict(path=part.relative_to(HERE).as_posix(),sha256=sha(part),
                         start=count/30,duration=float(stream["duration"]),frames=int(stream["nb_frames"])))
        count+=int(stream["nb_frames"])
    if count!=int(ffprobe(movie)["video"]["nb_frames"]): raise ValueError("incomplete split for "+str(movie))
    return rows

def describe(build,folder,clip_rows):
    cfg=read(HERE/(folder+"-input.json"))
    records = []
    splits = {}
    for movie, clip in clip_rows.items():
        p=HERE/movie
        if sha(p)!=clip["sha256"]: raise ValueError(p)
        parts=access(p,clip)
        if parts:
            splits[p.relative_to(HERE).as_posix()]=parts
        link=p.relative_to(HERE).as_posix()
        stills=(p.parent/(p.stem+"-stills")/"index.md").relative_to(HERE).as_posix()
        line=f'| [{link}]({link}) | {clip["width"]} × {clip["height"]} | {clip["video_s"]:.2f} s | [{clip["chapters"]} stills]({stills}) |'
        records.append(line)
    part_links = [f'- [{row["path"]}]({row["path"]}) starts at {row["start"]:.2f} s in {movie}.' for movie,rows in splits.items() for row in rows]
    (HERE/(folder+"-parts.json")).write_text(json.dumps(splits,indent=2),encoding="utf8")
    notes=(HERE/(folder+"-notes.md")).read_text(encoding="utf8")
    text=f"""# Confetti Afterparty · {folder.upper()} Windows review

Review the candidate from clean revision {build['build']}. The Windows SHA-256 is {build['sha256']}. All paths below are local and relative to this file. The [ten-category rubric](../../docs/consolidation-and-quality.md) defines the target. Rate only what you actually saw, heard, or checked. Report timestamps, blocking issues, and what the evidence cannot show. For unsupported video or sound, use the timecoded stills and mark the limitations. Keep every unknown category blank and give the possible range.

## Recordings

The {len(clip_rows)} movies contain {build['chapters']} chapter marks over {build['seconds']/60:.1f} minutes of separate runs. Use local offline decoding. No file uploads, media APIs, external services or playback on the desktop. If you cannot watch internally without transferring a file, inspect the provided stills or use ffmpeg locally. Frames are sampled, timed against the game-only Master mix and encoded at 30 fps with holds. Each index links one frame per chapter. Some markers are extremely brief or coincide with a stage change. Use receipts for actions that finish between draws. A leading ‘fresh’ tag on side movies marks recorder startup.

| Local file | Image size | Duration | Chapter index |
|---|---:|---:|---|
"""+"\n".join(records)+"\n\n"
    if splits:
        text+="### Shorter copies for readers limited to 100 MB\n\nThese are stream-copy splits with the same frame counts. Use the original movie index for chapters. See ["+folder+"-parts.json]("+folder+"-parts.json) for hashes.\n\n"+"\n".join(part_links)+"\n\n"
    text+=f"""## Same-build checks

- [Audit]({folder}-audit.json) lists the principal movie hashes, both-preset room comparison, resolutions and audio lengths.
- [Clean Windows startup](../../{cfg['build']}/verification.json) and [{build['focused']} source fixtures](../../{cfg['focused']}/summary.json). Native walkthroughs use exact copies of this executable, isolated saves, hidden desktops and the Dummy driver.
- [Hotel]({cfg["hotel"]}/summary.json) includes the hotel opening at normal speed, reopening the ending and an independent interrupted-sale replay. [Handoff]({cfg["handoff"]}/receipt.json) resumes this ending and enters Sunrise through play.
- [Normal]({cfg["normal"]}/tour.json) and [Low]({cfg["low"]}/tour.json) are independent nine-room rehearsals. [Branch checks]({cfg["branches"]}/receipt.json) use a held fourth rank. Inspect quota-gate-6.png and quota-gate-7.png as well as the two full clears in that directory.
- Each supplementary run has a summary.json at its top level, plus godot.log, markers.json, native snapshots and capture.json beside each movie.

"""
    if cfg.get("title"):
        text+=f"""- [New Game and Resume Game]({cfg["title"]}/summary.json) covers two different save states at both resolutions. The hotel case tests starting, pausing, cancelling a restart and confirming it. The Tour-only case uses a copied older checkpoint. The handoff movie shows two Resume Game selections around an actual rear-door crossing.

"""
    text+=notes
    target=HERE/(folder+"-review.md")
    if not target.is_file() or text != target.read_text(encoding="utf8"):
        target.write_text(text,encoding="utf8")
    print(target, len(clip_rows), len(part_links))

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("batch")
    parser.add_argument('--story',type=Path,help='Supplemental assisted run under evidence/. Requires audited ledger and chapter index.')
    parser.add_argument('--ledger',type=Path)
    args=parser.parse_args()
    audit=read(HERE/(args.batch+"-audit.json"))
    if args.story is not None:
        if not args.ledger:
            parser.error("--story also requires --ledger")
        story = args.story.resolve(strict=True)
        ledger = args.ledger.resolve(strict=True)
        for path in (story, ledger):
            if not path.is_relative_to(HERE.parent):
                raise ValueError(f"Expected an evidence path, got {path}")
        record = read(story / "receipt.json")
        result = read(ledger)
        cfg = read(HERE/(args.batch+"-input.json"))
        verify = runpy.run_path(str(ROOT/"scripts/whole-game/run-story.py"))["verify_run"]
        verified = verify(story, (HERE/cfg["handoff"]).resolve(strict=True), None)
        for key in ("complete", "origin", "totals", "miss_first"):
            if result[key] != verified[key]:
                raise ValueError("Assisted audit does not match native event stream: "+key)
        trial = record["sha256"] == audit["sha256"] and record["revision"] == audit["build"]
        if (not trial or record["exit"] or record["dropped"] or record["foreground_samples"] <= 0
                or not all(record[k] is True for k in ("clip_same", "native", "private_desktop", "source_unchanged", "assisted"))
                or not result["complete"] or record["through"] != 8 or result["totals"]["sold"] != 414000000
                or abs(result["totals"]["active_s"] - record["simulated_s"]) > .001):
            raise ValueError("Incomplete assisted run or wrong revision")
        movie=Path(os.path.relpath(story / "assisted.mp4",HERE))
        probe=runpy.run_path(str(ROOT/"scripts/whole-game/audit-release.py"))["probe"]
        clip=probe(HERE/movie)
        markers=read(story/"markers.json")
        seconds=record["samples"]/record["rate"]
        if len(markers) != record["chapters"] or not markers:
            raise ValueError("Incomplete raw marker ledger")
        # The muxer inserts a startup tag and drops zero-duration chapters
        # when adjacent events share a Master mix block. Audit every marker.
        raw=[(0,"fresh")]+[(s[-1]/record["rate"],s[0]) for s in markers]
        muxed=[]
        for (a,title),(b,_) in zip(raw,raw[1:]+[(seconds,"")]):
            if b < a:
                raise ValueError("Out of order story markers")
            if round(b*1000)>round(a*1000):
                muxed.append(title)
        if muxed != clip["titles"] or abs(seconds - clip["audio_s"]) > .15:
            raise ValueError("Video and game-only signals disagree")
        if str(movie) in audit["clips"]:
            raise ValueError("Supplement already present")
        audit["clips"][str(movie)] = clip
        audit["chapters"]+=clip["chapters"]
        audit["seconds"]+=clip["video_s"]
        extra = dict(movie=movie.as_posix(), raw_events=len(markers), coincident=len(raw)-len(muxed), clip=clip, total_movies=len(audit["clips"]),
                     total_seconds=audit["seconds"], total_chapters=audit["chapters"],
                     windows_sha256=audit["sha256"], ledger_sha256=sha(ledger), receipt_sha256=sha(story/"receipt.json"))
        (HERE/(args.batch+"-supplement.json")).write_text(json.dumps(extra,indent=2),encoding="utf8")
    describe(audit,args.batch,audit["clips"])
