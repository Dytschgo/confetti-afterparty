"""Cross-check an entire chaptered batch against one clean Windows export."""
from pathlib import Path
import json,argparse,hashlib,subprocess,math

# Complete C04 route set. Extending the batch is allowed. Accidentally dropping
# a route from both the capture list and config must never yield a clean audit.
CORE_ROUTES = frozenset("detours passages collector garden depot shore current claim props foundry ballroom".split())

def require(condition, detail):
    if not condition:
        raise ValueError(str(detail))

def read(p):
    return json.loads(p.read_text(encoding="utf-8-sig"))

def sha(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest().upper()

def check_receipt(row,digest,where):
    require(row["sha256"].upper()==digest and row.get("passed",True),where)
    require(row["private_desktop"] and row["foreground_samples"]>0 and row["clip_same"],where)
    require(row["exit"]==0 and row.get("dropped",0)==0,where)

def probe(path):
    desc=json.loads(subprocess.check_output(["ffprobe","-loglevel","error","-show_streams",
                    "-show_chapters","-of","json",str(path)],timeout=45))
    streams={s["codec_type"]:s for s in desc["streams"]}
    v,a=streams["video"],streams["audio"]
    end=float(v["duration"])
    delta=abs(end-float(a["duration"]))
    chapters=desc["chapters"]
    require(end>0 and math.isfinite(end) and delta<.15 and len(chapters)>0 and a["channels"]==2,path)
    last=0.0
    for row in chapters:
        first=float(row["start_time"])
        stop=float(row["end_time"])
        require(first>=last-.002 and first<stop and stop<=end+.15 and row["tags"]["title"],path)
        last=stop
    digest=sha(path)
    stills=path.with_name(path.stem+"-stills")
    index=(stills/"index.md").read_text(encoding="utf8")
    lines=index.splitlines()
    require(len(lines)==len(chapters)+2 and lines[1]==digest.lower(),stills)
    for i,row in enumerate(chapters):
        start,stop=float(row["start_time"]),float(row["end_time"])
        sample=min(end-.08,start+min(.8,(stop-start)/2))
        frame=stills/f"{i:02d}_{int(sample//60):02d}-{sample%60:05.2f}.jpg"
        link=f"- {start:.2f} to {stop:.2f} s [{row['tags']['title']}]({frame.name})"
        require(link==lines[i+2] and frame.is_file() and frame.stat().st_size>0,frame)
    return {"sha256":digest, "chapters":len(chapters), "titles":[r["tags"]["title"] for r in chapters], "width":v["width"], "height":v["height"],
            "video_s":end,"audio_s":float(a["duration"]),"audio_rate":int(a["sample_rate"])}

def audit_ui(root, hotel, group, digest):
    # The UI route uses the same earned hotel saves, never a prepared album.
    directory=root/group
    presets=read(directory/"summary.json")
    require(set(presets)=={"normal","low"},directory)
    paths=[]
    for preset,row in presets.items():
        target=directory/preset
        check_receipt(row,digest,target)
        require(row==read(target/"receipt.json") and row["passed"] and row["source_unchanged"]
                and row["low"]==(preset=="low") and row["reload"] and row["pause_W_ticks"]==20
                and row["dance_left"]>0 and row["revision_after"]>row["revision_before"],target)
        photos={"room-0-before.png","room-0-after.png","room-1-before.png"}
        require(photos|{"shift-0.save","shift-1.save"}==set(row["copies"]),target)
        for name,value in row["copies"].items():
            require(sha(hotel/"walk-save"/name)==value,target/name)
            if name in photos:
                require(sha(target/"shift"/name)==value,target/name)
        require(not (target/"shift/room-1-after.png").exists(),target)
        paths.append(target/"hotel-ui.mp4")
    require(presets["normal"]["dance_left"]==presets["low"]["dance_left"],directory)
    return paths


def audit_campaign(path, digest):
    manifest = read(path/"summary.json")
    require(manifest["pass"] and manifest["source_unchanged"] and manifest["sha256"].upper() == digest, path)
    seen = set()
    for case in manifest["cases"]:
        size, name = case["resolution"], case["case"]
        require(name in ("hotel","tour") and size in ("1920x1080","1280x720")
                and (size,name) not in seen, case)
        seen.add((size,name))
        require(case["driver"] == "Dummy" and case["private_desktop"] and
                case["clip_same"] and case["foreground_samples"] > 0, case)
        target = path/("normal" if size == "1920x1080" else "low")/name
        steps = read(target/"title.json")["steps"]
        if name == "hotel":
            states = ["title","settings","title","play","pause","title","play",
                      "confirm_new","title","play","play"]
            focus = {0:"StartButton",2:"StartButton",5:"ResumeButton",7:"CancelButton",8:"ResumeButton"}
        else:
            states = ["title","tour"]
            focus = {0:"ResumeButton"}
        require(case["shots"] == len(states) and [s["mode"] for s in steps] == states
                and all(steps[i]["focus"] == button for i,button in focus.items()), target)
        require(len({s["id"] for s in steps}) == len(states), target)
        for step in steps:
            name = step["id"]+".png"
            require(Path(name).name == name, name)
            with (target/name).open("rb") as f:
                head = f.read(24)
            require(head.startswith(b"\x89PNG\r\n\x1a\n") and
                    [int.from_bytes(head[i:i+4],"big") for i in (16,20)] == list(map(int,size.split("x"))), target/name)
    require(len(seen) == 4, "Both title presets and both save states are required")
    return {"manifest":sha(path/"summary.json"), "screens":sum(c["shots"] for c in manifest["cases"])}


def matched_outcome(path, row):
    """Compare the decisions and game state across the two graphics presets."""
    route = row["route"]
    if route in ("ballroom", "locator"):
        lines = (path/"godot.log").read_text(encoding="utf8").splitlines()
        if route == "ballroom":
            traces = [json.loads(s.removeprefix("BALLROOM_TRACE ")) for s in lines
                      if s.startswith("BALLROOM_TRACE ")]
            require(len(traces) == 1, path)
            trace = traces[0]
            require(trace["successful_q"] > 0 and trace["rank"] == trace["medals"] == 1
                    and trace["sales"][-1][1] == 1_000_000 and trace["purchases"]
                    and trace["winter_tick"] > trace["clear_tick"], path)
            return trace
        pulls = [s for s in lines if s.startswith("PULL tick=")]
        require(pulls and " live=0 " in pulls[-1] and " before=1 now=0 " in pulls[-1], path)
        return pulls
    data = read(path/(route+".json"))
    low = row["preset"] == "low"
    require(not data["issues"] and data["checks"] > 0 and len(data["shots"]) == row["shots"], path)
    if route == "choices":
        # Generated node names, rendered geometry and display time vary. Keep
        # the actual focused action and every economy field at every step.
        fields = ("shot","button","stage","rank","motor","upgrades","skills","cash",
                  "bin","removed","generation","stamp")
        require(all(s["low"] == low for s in data["shots"]), path)
        return [{k:s[k] for k in fields} for s in data["shots"]]
    require(data["low"] == low, path)
    if route == "relay":
        t = data["totals"]
        require(t["burst"] == sum(x["taken"] for x in t["casts"]) > 0
                and t["burst"]+t["primary"] == t["removed"]-t["start_removed"]
                and t["cash"] == t["start_cash"]+t["paid"] and t["bin"] == 0, path)
        return {"totals": t, "inputs": data["inputs"], "shots": data["shots"]}
    t = data["totals"]
    if route == "riptide":
        hits = data["jets"]
        require(len(data["shots"]) == 22 and t["jets"] and t["pearl"] and t["pumps"] == 3
                and [h["pearl"] for h in hits] == [False,True]
                and all(h["count"] > 0 and 8 < h["distance"] <= 10.001 for h in hits)
                and math.isclose(hits[1]["width"]-hits[0]["width"],0.8,abs_tol=1e-5)
                and t["sold"] == sum(h["count"] for h in hits) == 70_000_000 - t["left"]
                and t["held"] == 0 and t["paid"] > 0 and t["cash"] == 36_000 + t["paid"], path)
    if route == "orbital":
        require(len(data["shots"]) == 44 and set(t) == {"clock","lens"}
                and all(v["service_scraps"] == 1920 and v["radius"] == 6.0
                        and v["removed"] >= v["burst"] > 0 and v["cash"] == v["removed"]//1000
                        for v in t.values()), path)
    if route == "smith":
        crown = {s["name"]:s for s in data["shots"]}["15-mounted-crown"]
        require(len(data["shots"]) == 19 and t["temper"] == 2 and crown["gild"]
                and crown["mounted"] and crown["iris"] and crown["windshield"]
                and {cast["stage"] for cast in t["casts"] if cast["taken"] > 0} == {6,7,8}, path)
    return t


def paired_checks(groups):
    outcomes = {}
    for name, cases in groups.items():
        require(set(cases) == {"normal","low"}, name)
        a,b = [matched_outcome(*cases[p]) for p in ("normal","low")]
        require(a == b, f"{name} gameplay results differ between Normal and Low")
        outcomes[name] = a
    return outcomes


def main(c,root):
    require(CORE_ROUTES <= set(c["routes"]) and len(c["routes"])==len(set(c["routes"])),"Incomplete or repeated route list")
    build=Path(c["build"])
    verification=read(build/"verification.json")
    digest=sha(build/"candidate/ConfettiAfterparty.exe")
    require(verification["sha256"].upper()==digest and not verification["working_tree_dirty"]
            and verification["source_headless"]==verification["package_startup_headless"]=="pass",build)
    relay=subprocess.check_output(["git","show",verification["revision"]+":game/scale/grand_tour.gd"],timeout=15)
    if b"func _afterglow_available(" in relay:
        require(c.get("hotel_ui") and {"choices","relay","locator"}<=set(c["routes"]),
                "Missing C05 keyboard, skill, relay or locator evidence")
    campaign = None
    if b"campaign_tour_path" in relay:
        require(c.get("title"), "Missing campaign title and resume captures")
        campaign = audit_campaign(root/c["title"],digest)
    if b"func _fit_riptide(" in relay:
        require({"orbital","smith","riptide"} <= set(c["routes"]), "Missing late upgrade and linked discovery routes")
    focused=read(Path(c["focused"])/"summary.json")
    require(focused["revision"]==verification["revision"] and focused["status"]=="pass"
            and not focused["working_tree_dirty"] and focused["cases"] and all(x["status"]=="pass" for x in focused["cases"]),c["focused"])
    paths=[]
    hotel=root/c["hotel"]
    recap=read(hotel/"summary.json")
    require(recap["sha256"]==digest and recap["realtime"] and
            set(recap["phases"])=={"fresh","reopen","interrupt","finish-unload","paid-reopen"},hotel)
    for n,row in recap["phases"].items():
        check_receipt(row,digest,n)
        require(row["phase"]==n and row["frames"]>0 and row["samples"]>0 and row["dropped"]==0,n)
    fresh=recap["phases"]["fresh"]["milestones"]
    require(fresh["time_scale"]==1 and fresh["gate_open"] and fresh["full_clear"],hotel)
    paths.append(hotel/"hotel.mp4")
    if c.get("hotel_ui"):
        paths.extend(audit_ui(root,hotel,c["hotel_ui"],digest))
    rooms=[]
    for k in ("handoff","normal","low","branches"):
        p=root/c[k]
        receipt=read(p/"receipt.json")
        check_receipt(receipt,digest,p)
        require(receipt["passed"],p)
        if k=="handoff":
            require(receipt["big_sweep"]==1 and receipt["walk_metres"]>5,p)
            if "speech_check" in receipt:
                require(receipt["speech_check"] and receipt["shop_intro_finished"],p)
            if campaign:
                hooks = receipt["guard_hooks"]
                require(receipt["campaign_resume"] and len(hooks)==2
                        and all(h["pre_ready"] and h["path_ok"] and h["hotel"] for h in hooks),p)
            paths.append(p/"handoff.mp4")
        elif k=="branches":
            gates=receipt["quota_cases"]
            require(receipt["checks"]>=139 and {x["stage"] for x in gates}=={6,7}
                    and all(x["rank"]==4 and x["can_prestige_full"]==(x["stage"]==7)
                        and not x["false_prestige_offer"] for x in gates),p)
        else:
            tour=read(p/"tour.json")
            require(receipt["low"]==(k=="low") and tour["reload"] and tour["medals"]==511
                    and tour["prestige"]==5 and [x["stage"] for x in tour["rooms"]]==list(range(9)),p)
            rooms.append(tour["rooms"])
            paths.append(p/"grand-tour.mp4")
    require(rooms[0]==rooms[1],"Differences between normal and low tour results")
    routes=set()
    paired={}
    for group in c["extras"]:
        p=root/group
        rows=read(p/"summary.json")
        require(rows["sha256"]==digest,p)
        for key,row in rows["runs"].items():
            check_receipt(row,digest,p/key)
            require(key==row["preset"]+"/"+row["route"] and key not in routes and row["shots"]>0,key)
            routes.add(key)
            if row["route"] in {"ballroom","locator","choices","relay","smith","orbital","riptide"}:
                paired.setdefault(row["route"], {})[row["preset"]] = (p/key, row)
            paths.append(p/key/(row["route"]+".mp4"))
    require(routes=={q+"/"+r for q in ("normal","low") for r in c["routes"]},routes)
    outcomes=paired_checks(paired)
    films={str(p.relative_to(root)):probe(p) for p in paths}
    for group in c["extras"]:
        p=root/group
        for key,row in read(p/"summary.json")["runs"].items():
            info=films[str((p/key/(row["route"]+".mp4")).relative_to(root))]
            timeline=read(p/key/"chapters.json")
            marks=timeline["chapters"]
            expected=[title for (t,title),n in zip(marks,marks[1:]+[(timeline["seconds"],"")]) if round(n[0]*1000)>round(t*1000)]
            require(timeline["clock"]=="Master" and len(marks)==row["chapters"]+1 and expected==info["titles"],key)
            require(abs(info["audio_s"]-row["duration"])<.15,key)
    return dict(build=verification["revision"],sha256=digest,focused=len(focused["cases"]),
                campaign=campaign,phases=list(recap["phases"]),paired_rooms=rooms[0],quota_cases=gates,paired_outcomes=outcomes,
                chapters=sum(i["chapters"] for i in films.values()),seconds=sum(i["video_s"] for i in films.values()),clips=films)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    info=main(read(args.config),args.config.parent)
    with args.output.open("x",encoding="utf8") as f:
        json.dump(info,f,indent=2,ensure_ascii=False)
    print(info["build"], info["sha256"],len(info["clips"]), "clips,", info["chapters"],"chapters,",round(info["seconds"],2),"s")
