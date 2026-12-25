"""Offline companion to audit-release.py. Reads receipts, logs, raw sample markers
and ffprobe metadata. Run from project root with CONFIG NEW_OUTPUT_JSON.
Returns 1 on a mismatch. The output keeps all available results even on failure.
No launched game, decoding, re-encoding, or changes to existing evidence.
"""
from pathlib import Path
from bisect import bisect_left
import argparse
import ast
import json
import hashlib
import re
import subprocess

PROJECT = Path(__file__).resolve().parents[2]
PHASES = ("fresh","reopen","interrupt","finish-unload","paid-reopen")
SIZES = {"normal": (1920,1080), "low": (1280,720)}
SAMPLES = ["Arrival and suction", "Accelerated field pulls and reload",
           "Last scrap", "Station and workshop", "Mastery and exit"]


def read(p):
    return json.loads(p.read_text(encoding="utf-8-sig"))


def require(test, error):
    if not test:
        raise ValueError(str(error))


def signature(s):
    require(re.fullmatch("[a-fA-F0-9]{64}",s),"missing SHA-256")
    return s.upper()


def receipt(r, digest):
    require(signature(r["sha256"])==digest and r["exit"]==0 and r.get("passed",True)
            and r["private_desktop"] and r["clip_same"] and r["foreground_samples"]>0
            and not r.get("dropped",0),"invalid or cross-build receipt")


def raw(path,r):
    cap=read(path/"capture.json")
    require(cap["exported"] and cap["driver"]=="Dummy" and not cap["dropped"]
            and not cap["fault"] and cap["frames"],"failed capture")
    frames=cap["frames"]
    require(all(w<=ww and s<=ss for (w,s),(ww,ss) in zip(frames,frames[1:]))
            and 0<=frames[0][1]<=frames[-1][1]<=cap["samples"]
            and frames[-1][0]<=cap["wall_us"],"capture order")
    require(len(frames)==r["frames"] and r.get("samples",cap["samples"])==cap["samples"]
            and (path/"master.f32").stat().st_size==cap["samples"]*8,"raw sample/frame count")
    return cap


def movie(p, d, marks, times, size, ms=False, handoff=False):
    """marks = raw [sample, title] pairs, times = source sample clocks."""
    rate=d["rate"]
    total=d["samples"]
    require(times and 0<=times[0]<=times[-1]<=total and times==sorted(times),"bad frame clock")
    ends=times[1:]+[total]
    # Concat maps the first recorded image back to t=0.
    durations=[(e-s)/rate for s,e in zip([0]+times[1:],ends)]
    d.update(source_jpg_count=len(times),positive_duration_jpgs=sum(t>0 for t in durations),
             held_first_back_s=times[0]/rate,max_source_hold_s=max(durations),
             raw_seconds=total/rate,raw_marks=len(marks),zero_length=[],no_new_sample=[])
    require(marks and len(set(x[1] for x in marks))==len(marks),"duplicate raw titles")
    expected=[]
    for (s,title),(e,_) in zip(marks,marks[1:]+[(total,"")]):
        require(0<=s<=e<=total,"chapter outside raw clock")
        a,b=s/rate,e/rate
        if ms:
            a,b=round(a*1000)/1000,round(b*1000)/1000
        if b<=a:
            d["zero_length"].append(title)
            continue
        if bisect_left(times,e)==bisect_left(times,s):
            d["no_new_sample"].append(title)
        expected.append([a,b,title])
    if handoff:
        d["first_mark_raw_s"]=expected[0][0]
        expected[0][0]=0.0  # MP4 chapter track extends first title over the pre-roll
    if ms:
        timeline=read(p.parent/"chapters.json")
        require(timeline["clock"]=="Master" and abs(timeline["seconds"]-total/rate)<1e-6,
                "wrong chapters.json clock or length")
        rows=timeline["chapters"]
        require(len(rows)==len(marks) and all(t==name and abs(sec-s/rate)<1e-6
                for (sec,t),(s,name) in zip(rows,marks)),"derived chapter mismatch")
    meta=json.loads(subprocess.check_output(["ffprobe","-v","error","-show_chapters",
                   "-show_streams","-of","json",str(p)],timeout=45))
    streams=meta["streams"]
    [v]=[s for s in streams if s["codec_type"]=="video"]
    [a]=[s for s in streams if s["codec_type"]=="audio"]
    frames=meta["chapters"]
    d.update(dimensions=[v["width"],v["height"]],audio_s=float(a["duration"]),
             video_s=float(v["duration"]),encoded_chapters=len(frames),
             titles=[row["tags"]["title"] for row in frames],max_chapter_error_ms=0.)
    require(tuple(d["dimensions"])==size and a["channels"]==2 and int(a["sample_rate"])==rate,
            "wrong video dimensions, sample rate or channel count")
    require(abs(d["audio_s"]-total/rate)<.025 and abs(d["video_s"]-total/rate)<.15
            and abs(d["video_s"]-d["audio_s"])<.15,"encoded duration vs Master mismatch")
    require(len(frames)==len(expected),f"encoded {len(frames)} vs expected {len(expected)}")
    for row,(start,end,title) in zip(frames,expected):
        x,y=float(row["start_time"]),float(row["end_time"])
        err=max(abs(x-start),abs(y-end))
        require(row["tags"]["title"]==title and x<y and err<=.0011,
                f"{title} expected {start:.4f}-{end:.4f}, got {row}")
        d["max_chapter_error_ms"]=max(d["max_chapter_error_ms"],round(err*1000,4))


def logged(path):
    return (path/"godot.log").read_text(encoding="utf-8",errors="replace")


def tour(path,d,preset,digest):
    r=read(path/"receipt.json")
    receipt(r,digest)
    t=read(path/"tour.json")
    frames=t["frame_samples"]
    require(r["low"]==(preset=="low") and len(frames)==r["frames"]
            and len(set(frames))==len(frames) and (path/"master.f32").stat().st_size==8*t["samples"]
            and abs(t["samples"]/t["rate"]-r["seconds"])<1e-5,"Tour raw recording")
    c=t["chapters"]
    marks=[(x["sample"],x["name"]) for x in c]
    require(marks==[(int(s),name) for name,s in re.findall(r"CHAPTER (.+?) at sample (\d+)",logged(path))],
            "Tour log marks")
    require([row["stage"] for row in t["rooms"]]==list(range(9)) and
            [x[1] for x in marks]==[room["name"]+" | "+label for room in t["rooms"] for label in SAMPLES],
            "Tour chapter names/order")
    d["matches_checkout_probe"]=hashlib.sha256((PROJECT/"scripts/tour-walk.gd.txt").read_bytes()).hexdigest().upper()==signature(r["probe_sha256"])
    holds=[]
    for x,y in zip(c,c[1:]+[dict(frame=len(frames),sample=t["samples"])]):
        idx=x["frame"]
        require(0<=idx<=y["frame"]<=len(frames) and (not idx or frames[idx-1]<=x["sample"])
                and (idx==len(frames) or frames[idx]>=x["sample"]),"Tour frame/sample mismatch")
        if idx==y["frame"]:
            holds.append(dict(title=x["name"],seconds=(y["sample"]-x["sample"])/t["rate"]))
    d.update(probe=signature(r["probe_sha256"]),rate=t["rate"],samples=t["samples"],
             staging=t["limits"],no_draw=holds,final_reload_after_recording=True,
             accelerated_ids=sum(row["total"]-row["live_opening"]-1 for row in t["rooms"]),
             total_ids=sum(row["total"] for row in t["rooms"]),
             accelerated_deposits=sum(row["overhead_deposits"] for row in t["rooms"]))
    movie(path/"grand-tour.mp4",d,marks,frames,SIZES["low"])


def hotel(path,d,digest):
    summary=read(path/"summary.json")
    d["observer"]=signature(summary["observer_sha256"])
    require(summary["realtime"] and signature(summary["sha256"])==digest
            and tuple(summary["phases"])==PHASES,"incomplete or invalid real-time hotel phases")
    times,marks=[],[]
    d.update(samples=0,phase_starts_s={},phase_first_jpg_s={},
             staging="Five separate hotel processes concatenated. The last three use a separate transaction save.")
    for phase in PHASES:
        folder=path/phase
        r=summary["phases"][phase]
        receipt(r,digest)
        require(r==read(folder/"receipt.json"),"hotel receipt mismatch")
        cap=raw(folder,r)
        rate=d.setdefault("rate",cap["rate"])
        require(rate==cap["rate"] and [x[0] for x in cap["shots"]]==read(folder/"observer.json")["shots"],
                "hotel observer or rate")
        offs=d["samples"]
        d["phase_starts_s"][phase]=offs/rate
        d["phase_first_jpg_s"][phase]=cap["frames"][0][1]/rate
        marks.append((offs,phase))
        marks.extend((offs+s,n) for n,_,s in cap["shots"])
        times.extend(offs+(s if i else 0) for i,(_,s) in enumerate(cap["frames"]))
        d["samples"]+=cap["samples"]
    movie(path/"hotel.mp4",d,marks,times,SIZES["low"],ms=True)


def handoff(path,d,digest,hotel_name,speech):
    r=read(path/"receipt.json")
    receipt(r,digest)
    cap=raw(path,r)
    info=read(path/"handoff.json")
    require(r["source"]==Path(hotel_name).name and all(r[k]==v for k,v in info.items()),
            "handoff source or report")
    require({"shift-0.save","shift-1.save"}<=set(r["copies"]),"missing hotel generations")
    for name,claimed in r["copies"].items():
        require(Path(name).name==name and
                hashlib.sha256((path.parent/hotel_name/"walk-save"/name).read_bytes()).hexdigest().upper()==signature(claimed),
                f"copied source signature {name}")
    if speech:
        require(info["speech_check"] and info["shop_intro_finished"],"missing intro completion")
    require([x[0] for x in cap["shots"]]==read(path/"observer.json")["shots"],"handoff marks")
    if "campaign_resume" in info or any(s[0]=="05b-resume-game" for s in cap["shots"]):
        require(info.get("campaign_resume") is True and len(info["guard_hooks"])==2
                and all(h["pre_ready"] and h["path_ok"] and h["hotel"] for h in info["guard_hooks"])
                and [s[0] for s in cap["shots"][-2:]]==["05b-resume-game","06-reopened"],"campaign resume path")
    d.update(probe=signature(r["probe"]),observer=signature(r["observer"]),staging=info["limits"],
             speech_supported=speech,rate=cap["rate"],samples=cap["samples"])
    movie(path/"handoff.mp4",d,[(s,n) for n,_,s in cap["shots"]],[s for _,s in cap["frames"]],
          SIZES["low"],handoff=True)


def hotel_ui(path,d,digest,preset,hotel):
    r=read(path/"receipt.json")
    receipt(r,digest)
    require(Path(r["source"]).name==hotel.name and r["low"]==(preset=="low")
            and r["source_unchanged"] and r["reload"], "Hotel UI source or preset")
    cap=raw(path,r)
    marks=[(s,n) for n,_,s in cap["shots"]]
    # Older captures have no New Game dialog chapter or cancellation receipt.
    if "new_game_cancelled" in r:
        require(r["new_game_cancelled"] is True and len(marks)==15 and marks[-2][1]=="13b-new-game-cancel"
                and r["steps"][-2]["mode"]=="confirm_new" and r["steps"][-2]["focus"]=="CancelButton",
                "Hotel UI cancellation chapter")
    else:
        require(len(marks)==14 and all(n!="13b-new-game-cancel" for _,n in marks),"Legacy Hotel UI chapters")
    require([n for _,n in marks]==[i["label"] for i in r["steps"]]
            and marks==[(i["sample"],i["name"]) for i in r["chapters"]],"Hotel UI chapter order")
    require(all(i["preset_low"]==r["low"] for i in r["steps"][2:]),"Hotel UI preset changed")
    d.update(probe=signature(r["probe"]),observer=signature(r["observer"]),rate=cap["rate"],
             samples=cap["samples"],staging="Keyboard route on copied hotel ending")
    movie(path/"hotel-ui.mp4",d,marks,[s for _,s in cap["frames"]],SIZES["low"],handoff=True)


def extra(path,d,digest,row,key):
    receipt(row,digest)
    preset,route=key.split("/")
    require(row==read(path/"receipt.json") and row["preset"]==preset and row["route"]==route,
            "side route receipt")
    cap=raw(path,row)
    raw_rows=read(path/"markers.json")
    events=[(name,int(tick),int(ms)*1000) for name,tick,ms in
            re.findall(r"CHAPTER (.+?) at tick (\d+) wall_ms (\d+)",logged(path))]
    require(events==[tuple(m[:3]) for m in raw_rows] and len(events)==row["chapters"],
            "missing or changed side-route log chapter")
    rate=cap["rate"]
    require(rate==row["rate"] and abs(cap["samples"]/rate-row["duration"])<1e-5,"side route clock")
    wall=[f[0] for f in cap["frames"]]
    marks=[(0,"fresh")]
    errors=[]
    for title,tick,event,s in raw_rows:
        i=min(bisect_left(wall,event),len(wall)-1)
        if i and abs(wall[i-1]-event)<abs(wall[i]-event):
            i-=1
        require(s==cap["frames"][i][1],"chapter not rounded to nearest captured frame")
        errors.append(abs(wall[i]-event)/1000)
        marks.append((s,title))
    d.update(probe=signature(row["probe"]),observer=signature(row["observer"]),
             samples=cap["samples"],rate=rate,marker_ticks=[e[1] for e in events],
             max_marker_rounding_ms=max(errors),staging="Prepared route. 'fresh' is synthetic pre-roll.",
             staging_log=[x for x in logged(path).splitlines() if x.startswith("STAGED")],
             same_tick_pairs=[[a[0],b[0]] for a,b in zip(events,events[1:]) if a[1]==b[1]])
    movie(path/(route+".mp4"),d,marks,[s for _,s in cap["frames"]],SIZES[preset],ms=True)


def inspect(config):
    cfg=read(config)
    base=config.parent
    verify=read(PROJECT/cfg["build"]/"verification.json")
    digest=signature(verify["sha256"])
    revision=verify["revision"]
    require(re.fullmatch(r"[0-9a-fA-F]{40}",revision),"build revision")
    script=subprocess.check_output(["git","show",revision+":game/scale/tour.gd"],cwd=PROJECT,timeout=15)
    speech=bool(re.search(rb"(?m)^var introduction_started\b",script))
    # A survey of the hotel props must run without triggering the automated
    # hotel walk. Only its flag spelling differs on the copied observer.
    source=subprocess.check_output(["git","show",revision+":scripts/private-hotel-run.py"],cwd=PROJECT,timeout=15)
    tree=ast.parse(source.decode("utf-8-sig"))
    [observer]=[ast.literal_eval(node.value) for node in tree.body if isinstance(node,ast.Assign) and
                any(isinstance(t,ast.Name) and t.id=="OBSERVER" for t in node.targets)]
    def expected_signature(text):
        return hashlib.sha256(text.replace("\n","\r\n").encode("utf8")).hexdigest().upper()
    observer_hash=expected_signature(observer)
    prop_hash=expected_signature(observer.replace("--walk=","--prop-room="))
    errors=[]
    films={}
    result=dict(build=revision,sha256=digest,errors=errors,clips=films,preset_differences={},
                limits="Metadata and raw sample timelines only. No proof of content identity, listening quality, uncropped cues, gameplay duration or FPS. Driver hashes compared across presets, not authenticated.")
    def attempt(label,action):
        try:
            action()
        except Exception as exc:
            errors.append(f"{label}: {type(exc).__name__} {exc}")

    def run(key,folder,fn,*args):
        d=films[key]=dict(folder=str(folder))
        attempt(key,lambda: fn(folder,d,*args))

    run("hotel",base/cfg["hotel"],hotel,digest)
    if "observer" in films["hotel"] and films["hotel"]["observer"]!=observer_hash:
        errors.append("hotel observer differs from the exported revision")
    if cfg["handoff"]:
        run("handoff",base/cfg["handoff"],handoff,digest,cfg["hotel"],speech)
    else:
        errors.append("handoff folder not assigned")
    for preset in SIZES:
        run(preset+"/tour",base/cfg[preset],tour,preset,digest)
        if cfg.get("hotel_ui"):
            run(preset+"/hotel-ui",base/cfg["hotel_ui"]/preset,hotel_ui,digest,preset,base/cfg["hotel"])
    for group in cfg["extras"]:
        folder=base/group
        try:
            summary=read(folder/"summary.json")
            require(summary["staged"] and signature(summary["sha256"])==digest,"side route summary")
            for key,row in summary["runs"].items():
                require(key not in films,"duplicate "+key)
                run(key,folder/key,extra,digest,row,key)
        except Exception as exc:
            errors.append(f"{group}: {exc}")
    expect={"hotel","handoff"}|{s+"/"+r for s in SIZES for r in ["tour",*cfg["routes"]]}
    if cfg.get("hotel_ui"):
        expect.update(q+"/hotel-ui" for q in SIZES)
    if expect!=set(films):
        errors.append("unexpected/missing clips "+str(sorted(expect.symmetric_difference(films))))
    def pair(route):
        a,b=[films[s+"/"+route] for s in SIZES]
        require(a["probe"]==b["probe"],"mismatched probe signatures")
        if route=="hotel-ui":
            require(a["observer"]==b["observer"],"UI observer mismatch")
        elif route!="tour":
            require(a["observer"]==b["observer"]==(prop_hash if route=="props" else observer_hash),"observer mismatch")
        require(a["titles"]==b["titles"],"mismatched preset chapter order")
        result["preset_differences"][route]=dict(
            normal_minus_low_s=a["raw_seconds"]-b["raw_seconds"],
            changed_marker_indices=[i for i,(x,y) in enumerate(zip(a.get("marker_ticks",[]),
                b.get("marker_ticks",[]))) if x!=y])
    paired=["tour",*cfg["routes"]]
    if cfg.get("hotel_ui"):
        paired.append("hotel-ui")
    for route in paired:
        if all("titles" in films.get(q+"/"+route,{}) for q in SIZES):
            attempt(route,lambda:pair(route))
    result["ok"]=not errors
    return result


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("config",type=Path)
    ap.add_argument("output",type=Path)
    args=ap.parse_args()
    report=inspect(args.config)
    with args.output.open("x",encoding="utf8") as out:
        json.dump(report,out,indent=2,ensure_ascii=False,allow_nan=False)
    print(len(report["clips"]),"clips,",len(report["errors"]),"timeline discrepancies")
    for err in report["errors"]:
        print(err)
    raise SystemExit(int(not report["ok"]))
