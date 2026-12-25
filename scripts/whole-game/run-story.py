"""Verify the nine-contract Guest 101 story on an isolated Windows package."""
import hashlib
import argparse
import json
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import tempfile
import time
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
ledger = SimpleNamespace(**runpy.run_path(str(HERE / "audit-story.py")))
require = ledger.need
read = ledger.read
def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()



def hotel_origin(handoff, package_sha, previous_sha):
    # Read only explicit receipts and copied QA artifacts. A recorded absolute
    # filename is metadata, never a source to discover or follow.
    receipt = read(handoff/"receipt.json")
    proof = read(handoff/"handoff.json")
    name = receipt["source"]
    require(re.fullmatch(r"[\w-][\w.-]*", name) and name not in (".",".."), "hotel name")
    hotel = handoff.parent/name
    require(hotel.resolve()==hotel, "unexpected hotel link")
    summary = read(hotel/"summary.json")
    fresh = summary["phases"]["fresh"]
    prior = receipt["sha256"]
    require(prior == summary["sha256"] == fresh["sha256"] and re.fullmatch("[A-F0-9]{64}",prior)
            and fresh["phase"]=="fresh" and fresh["save"]=="walk-save" and fresh["exit"]==0
            and fresh["private_desktop"] and fresh["foreground_samples"]>0 and fresh["clip_same"]
            and fresh["milestones"]["gate_open"] and not fresh["dropped"], "hotel origin")
    if previous_sha:
        require(prior != package_sha and prior == previous_sha.upper(),"different-build handoff digest")
    else:
        require(prior == package_sha,"need same package handoff or explicitly pin --prior-sha256")
    require(receipt["passed"] and receipt["exit"]==0 and receipt["private_desktop"]
            and receipt["foreground_samples"]>0 and receipt["clip_same"] and receipt["big_sweep"]==1
            and receipt["generation"]==1 and receipt["shop_intro_finished"] and receipt["speech_check"]
            and receipt["hotel_revision"]>0 and abs(receipt["radius_m"]-0.87)<0.001
            and proof["big_sweep"]==1 and proof["generation"]==1 and all(receipt[k]==v for k,v in proof.items()),"incomplete handoff")
    for slot in ("shift-0.save","shift-1.save"):
        require(digest(hotel/"walk-save"/slot).upper()==receipt["copies"][slot],"changed hotel "+slot)
    tour = handoff/"shift"/"grand-tour-v1"
    require(not tour.is_symlink() and tour.resolve()==tour and signatures(tour)==ledger.HOTEL,
            "expected untouched earned Big Sweep I entry")
    return dict(hotel=name,handoff=handoff.name,sha256=prior,mode="migration" if previous_sha else "same-build",
                receipt=digest(handoff/"receipt.json"),hotel_summary=digest(hotel/"summary.json"))


def signatures(folder):
    files=list(folder.glob("tour-*.save"))
    require(all(p.is_file() and not p.is_symlink() for p in files),"unexpected handoff link")
    return {p.name:digest(p) for p in files}


def verify_package(receipt, actual, expected):
    require(actual == receipt["sha256"] == expected.upper() and re.fullmatch("[0-9A-F]{64}",actual)
            and re.fullmatch("[a-f0-9]{40}",receipt["revision"]) and receipt["working_tree_dirty"] is False
            and receipt["source_headless"]=="pass" and receipt["package_startup_headless"]=="pass",
            "expected a clean verified release package")


def verify_run(root, handoff, previous_sha):
    receipt=read(root/"receipt.json")
    require(re.fullmatch("[0-9a-f]{40}", receipt["revision"]) and re.fullmatch("[A-F0-9]{64}", receipt["sha256"]), "invalid package metadata")
    origin=hotel_origin(handoff,receipt["sha256"],previous_sha)
    require(receipt.get("origin",origin)==origin and receipt["probe"].lower()==probe_digest(),"observer or handoff changed")
    result=ledger.audit(root)
    source=result["segments"][0]["source"]
    require(receipt["source"].replace("\\","/")==source and source.endswith("/shift/grand-tour-v1"), "source mismatch")
    result["origin_check"]=origin
    return result


def probe_bytes():
    return (HERE/"story.gd.txt").read_text(encoding="utf-8").encode("utf-8")


def probe_digest():
    return hashlib.sha256(probe_bytes()).hexdigest()


def evidence_wake(folder,message):
    with (folder/"runner.log").open("a",encoding="utf8") as f:
        print(message,file=f)
    print(message,flush=True)

def observer(hotel):
    return hotel.OBSERVER.replace('func _exit_tree() -> void:', '''
var notes := []
func chapter(title: String) -> void:
    if stream==null:
        get_tree().quit(20)
        return
    _drain()
    notes.append([title,Engine.get_frames_drawn(),Time.get_ticks_usec()-started,samples])

func _exit_tree() -> void:
    if stream!=null:
        var f_out := FileAccess.open(folder.path_join("markers.json"),FileAccess.WRITE)
        f_out.store_string(JSON.stringify(notes))
        f_out.close()
'''.replace('    ','\t').rstrip())

def main(a):
    handoff=a.handoff.resolve(strict=True)
    if a.check_run:
        require(not any((a.out,a.package,a.sha256,a.native,a.low,a.raw)), "offline mode only")
        result=verify_run(a.check_run.resolve(strict=True),handoff,a.prior_sha256)
        if a.verification:
            meta=result["segments"][0]
            baseline=json.loads(a.verification.read_text(encoding="utf-8-sig"))
            verify_package(baseline,meta["package"],meta["package"])
            recorded=read(a.check_run/"receipt.json")
            if "verification" in recorded:
                require(recorded["verification"]==digest(a.verification), "verification receipt changed")
            require(meta["revision"]==baseline["revision"], "revision mismatch")
        print(result["origin_check"],result["totals"])
        return
    require(not a.verification and a.out and a.package and a.sha256,"provide --out, --package and --sha256")
    target=a.out.resolve()
    require(not target.exists() and not a.out.is_symlink() and handoff not in target.parents and (handoff.parent/read(handoff/"receipt.json")["source"]) not in target.parents,"fresh output outside handoff required")
    original=a.package.resolve(strict=True)
    require(original.parent.name=="candidate" and original.name=="ConfettiAfterparty.exe","verified candidate path")
    source=original.parent.parent/"verification.json"
    verification_hash=digest(source)
    receipt=json.loads(source.read_text(encoding="utf-8-sig"))
    hash_=digest(original).upper()
    verify_package(receipt,hash_,a.sha256)
    origin=hotel_origin(handoff,hash_,a.prior_sha256)
    checkpoint=handoff/"shift"/"grand-tour-v1"
    start={k:v.upper() for k,v in signatures(checkpoint).items()}
    extra=SimpleNamespace(**runpy.run_path(str(HERE/"run-extra.py")))
    win, hotel, PRESETS=extra.win,extra.hotel,extra.PRESETS
    require(not a.native or hasattr(extra,"launch_isolated"),"install run-extra.py launch_isolated helper")
    target.mkdir(parents=True)
    require(shutil.disk_usage(target).free >= (8 if a.native else 1)*1024**3,"Check disk budget")
    (target/"assisted.gd.txt").write_bytes(probe_bytes())
    preset = "low" if a.low else "normal"
    evidence_wake(target,f"Assisted {preset} from {checkpoint} through 8, native={a.native}")
    with tempfile.TemporaryDirectory(prefix="Guest101-") as tmp:
        home=Path(tmp)
        exe=home/"Test.exe"
        d=home/"probe.gd"
        o=home/"observe.gd"
        shutil.copyfile(original,exe)
        require(hash_==win.sha(exe),"Changed copy")
        shutil.copyfile(target/"assisted.gd.txt",d)
        cfg = '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n[autoload]\n'
        if a.native:
            o.write_text(observer(hotel),encoding="utf-8")
            cfg += f'CaptureObserver="{o.as_posix()}"\n'
            hotel.write(target/"observer.json", dict(fps=a.fps, shots=[]))
        cfg += f'Probe="{d.as_posix()}"\n[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n'
        (home/"override.cfg").write_text(cfg,encoding="utf-8")
        args = [str(exe),"--audio-driver","Dummy"]
        args += ["--resolution",PRESETS[preset]] if a.native else ["--headless"]
        args += ["--log-file",str(target/"godot.log"),"--",target.as_posix(),
                 "--save-dir="+target.as_posix()+"/shift","--from="+checkpoint.as_posix(),"--through=8"]
        if a.native:
            args += ["--walk="+target.as_posix(),"--record="+target.as_posix()]
        if a.low:
            args.append("--low")
        tic=time.monotonic()
        if a.native:
            polls=extra.launch_isolated(home,target,args,a.timeout,5*1024**3)
        else:
            polls=0
            with (target/"console.log").open('wb') as output:
                done=subprocess.run(args,stdin=subprocess.DEVNULL,stdout=output,stderr=subprocess.STDOUT,cwd=home,
                    creationflags=subprocess.CREATE_NO_WINDOW|subprocess.BELOW_NORMAL_PRIORITY_CLASS,timeout=a.timeout)
            require(done.returncode==0,(done.returncode,target/"godot.log"))
        duration=time.monotonic()-tic
        require(digest(source)==verification_hash and hotel_origin(handoff,hash_,a.prior_sha256)==origin and win.sha(original)==win.sha(exe)==hash_, "Source changed")
        log=(target/"godot.log").read_text(encoding="utf-8",errors="replace")
        # Release builds may buffer stdout. The final controller record is flushed to JSON as well.
        require("ERROR:" not in log and "ASSISTED FAILED" not in log and "ASSISTED PASS" in log, target/"godot.log")
        results=hotel.read(target/"summary.json")
        require(results["through"]==8 and results["miss_first"] is False and
                results["stages"][-1]["stage"]==8 and
                log.count("ASSISTED SPLIT PASS")==len(results["stages"]), "Incomplete route")
        record=dict(sha256=hash_, verification=verification_hash, origin=origin, revision=receipt["revision"], copies=start, source_unchanged=True, source=str(checkpoint),
                    preset=preset, route="assisted", through=8, miss_first=False,
                    assisted=True, native=a.native, private_desktop=a.native, foreground_samples=polls,
                    clip_same=True if a.native else None, exit=0, probe=win.sha(d), wall_s=duration, simulated_s=results["sim_s"])
        if a.native:
            cap=hotel.read(target/"capture.json")
            markers=hotel.read(target/"markers.json")
            require(cap["exported"] and cap["driver"]=="Dummy" and not cap["fault"] and not cap["dropped"]
                and cap["rate"]>0 and cap["frames"] and (target/"master.f32").stat().st_size==8*cap["samples"]
                and cap["samples"]>0 and markers and markers[-1][-1]<=cap["samples"],"Incomplete media")
            require(len(list(target.glob("??????.jpg")))==len(cap["frames"]),"Frame mismatch")
            require(results["native_frames"]>=results["totals"]["ticks"] and
                    duration+1>=results["sim_s"],"Missing rendered steps")
            record.update(frames=len(cap["frames"]),rate=cap["rate"],samples=cap["samples"],
                dropped=0,chapters=len(markers),observer=win.sha(o),fps_ceiling=a.fps)
        hotel.write(target/"receipt.json",record)
        hotel.write(target/"story-audit.json",verify_run(target,handoff,a.prior_sha256))
        evidence_wake(target, "PASS " + str(record))
    if a.native and not a.raw:
        extra.encode(target)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--handoff",type=Path,required=True,help="completed handoff.py output")
    p.add_argument("--verification",type=Path,help="also match original verification.json in offline mode")
    p.add_argument("--check-run",type=Path,help="offline audit of completed route only")
    p.add_argument("--out",type=Path,help="new output directory")
    p.add_argument("--package",type=Path)
    p.add_argument("--sha256",help="expected package hash")
    p.add_argument("--prior-sha256",help="explicitly exercise a different build's earned handoff")
    p.add_argument("--native",action="store_true",help="private Windows desktop, Dummy game recording")
    p.add_argument("--low",action="store_true")
    p.add_argument("--raw",action="store_true",help="skip native video encoding")
    p.add_argument("--timeout",type=int,default=1800,choices=range(15,7201),metavar="SECONDS")
    p.add_argument("--fps",type=int,choices=range(1,31),default=12,metavar="HZ")
    main(p.parse_args())
