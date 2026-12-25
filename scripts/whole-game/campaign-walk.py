"""Isolated capture of the connected game. Never runs a candidate in its own directory."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import tempfile

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
extra=runpy.run_path(str(HERE/"run-extra.py"))
media=runpy.run_path(str(HERE/"campaign-media.py"))
win=extra["win"]
hotel=extra["hotel"]
launch=extra["launch_isolated"]
presets=extra["PRESETS"]
BUDGETS={"c06":1500,"c06-resume":100}
BUDGETS.update(hand=110,cashier=100,frontdesk=100,hotel=800,gallery=120,journey=5400,clock=300,annex=300,tide=300,
             coach=300,garden=240,restart=180,shipment=180,arena=500,aurora=500,forge=500)
ACTORS={"c06":("c06-floor",),"c06-resume":("c06-floor",)}
ACTORS.update(hand=(),cashier=(),journey=("campaign-tour","floor-walk"),
            **{key:("campaign-side",) for key in ("clock","annex","tide","coach")},
            **{key:("campaign-perks",) for key in ("garden","restart","shipment")},
            **{key:("campaign-machines","campaign-side") for key in ("arena","aurora","forge")})


def run(a):
    build=a.build.resolve(strict=True)
    exe=build/"candidate"/"ConfettiAfterparty.exe"
    proof=hotel.read(build/"verification.json")
    digest=win.sha(exe)
    if proof["sha256"] != digest or proof["working_tree_dirty"]:
        raise ValueError("Expected a verified clean executable")
    win.require_idle_player()
    out=a.out.resolve()
    out.relative_to(ROOT/"evidence")
    first=a.route=="c06"
    resume=a.route=="c06-resume"
    if first or resume:
        # This branch is restricted to the new isolated capture tree. Only
        # a completed recording from the exact same bytes can feed Resume.
        out.relative_to(ROOT/"evidence"/"collection06")
        if out.parent != ROOT/"evidence"/"collection06":
            raise ValueError("Choose a direct comparison folder under evidence/collection06")
        if resume and (not out.is_dir() or hotel.read(out/"summary.json")["sha256"]!=digest):
            raise ValueError("Mismatched first recording")
    if (out.exists() and not resume) or out.name in ("candidate","shift","dist"):
        raise ValueError("Supply a fresh evidence directory")
    out.mkdir(parents=True,exist_ok=resume)
    manifest=out/("resume-summary.json" if resume else "summary.json")
    if manifest.exists():
        raise FileExistsError(manifest)
    results={}
    summary=dict(package=str(exe),sha256=digest,revision=proof["revision"],fps_ceiling=a.fps,
        route=a.route,staged=a.route not in ("journey","hotel","c06","c06-resume"),assisted=True,clock="Shared draw clock with game-only Master capture",runs=results)
    hotel.write(manifest,summary)
    for preset in (presets if a.preset=="both" else [a.preset]):
        target=out/preset/a.route
        target.mkdir(parents=True)
        if resume:
            prior=out/preset/"c06"
            media["audit"](prior,digest)
            if not hotel.read(prior/"campaign.json")["pass"]:
                raise ValueError("Previous run did not close normally")
            (target/"shift").mkdir()
            proof_of_copy={}
            for index in range(2):
                source=prior/"shift"/f"journey-{index}.save"
                if source.resolve(strict=True)!=source or source.stat().st_nlink!=1:
                    raise ValueError("The capture profile must consist of independent regular files")
                restored=target/"shift"/source.name
                before=win.sha(source)
                shutil.copyfile(source,restored)
                if before!=win.sha(source) or before!=win.sha(restored):
                    raise ValueError("Recording changed before cold Resume")
                proof_of_copy[source.name]=before
            hotel.write(target/"resume-source.json",proof_of_copy)
        hotel.write(target/"observer.json",dict(fps=a.fps,shots=[],clock_policy=media["CLOCK_POLICY"]))
        # Reserve JPEGs, stereo float PCM, PNGs, and emergency space for each run.
        seconds = BUDGETS[a.route]
        image_budget = 530_000 if preset=="normal" else 300_000
        reserve = (5 * 1024**3 + seconds * (a.fps * image_budget + 48000 * 8))
        if shutil.disk_usage(out).free < max(reserve, 10*1024**3):
            raise ValueError("Insufficient space")
        with tempfile.TemporaryDirectory(prefix="ConnectedProof-") as folder:
            home=Path(folder)
            copy=home/"Test.exe"
            shutil.copyfile(exe,copy)
            if win.sha(copy)!=digest:
                raise ValueError("Copy mismatch")
            observer=home/"observer.gd"
            shutil.copyfile(HERE/"campaign-observer.gd.txt",observer)
            driver=home/"capture.gd"
            source=(HERE/("campaign-c06.gd.txt" if first or resume else "campaign-walk.gd.txt")).read_bytes()
            for fragment in (() if first or resume else ("campaign-cashier","campaign-hand")):
                source+=b"\n"+(HERE/(fragment+".gd.txt")).read_bytes()
            driver.write_bytes(source)
            actors={}
            for script in ACTORS.get(a.route,()):
                implementation=ROOT/"scripts"/"whole-game"/(script+".gd.txt")
                dest=home/(script+".gd")
                shutil.copyfile(implementation,dest)
                actors[script]=win.sha(dest)
            for script in (driver,observer,*(home/(name+".gd") for name in actors)):
                shutil.copyfile(script,target/script.name)
            (home/"override.cfg").write_text(
                f'[autoload]\nCaptureObserver="{observer.as_posix()}"\nCampaignProof="{driver.as_posix()}"\n'
                '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n',encoding="utf8")
            args=[str(copy),"--audio-driver","Dummy","--resolution",presets[preset],"--log-file",
                str(target/"godot.log"),"--",target.as_posix(),"--save-dir="+(target/"shift").as_posix(),
                "--record="+target.as_posix(),"--journal="+target.as_posix(),"--preset="+preset,"--route="+a.route]
            if first or resume:
                args.append("--collection-06")
            if a.route in ACTORS or a.route=="hotel":
                args[3:3]=["--fixed-fps","60"]
            print("Recording",target,flush=True)
            count=launch(home,target,args,BUDGETS[a.route],3*1024**3)
            # Preserve independently verifiable launch metadata even if media validation fails.
            if win.sha(exe)!=digest or win.sha(copy)!=digest:
                raise RuntimeError("The packaged game changed during the recording")
            launch_record=dict(preset=preset,route=a.route,sha256=digest,revision=proof["revision"],
                    probe=win.sha(driver),observer=win.sha(observer),actors=actors,private_desktop=True,
                    foreground_samples=count,clip_same=True,exit=0)
            hotel.write(target/"launch.json",launch_record)
            data=media["validate"](target,a.route,preset)
            result=hotel.read(target/"campaign.json")
            if not result["pass"] or result["low"]!=(preset=="low") or len(result["shots"])!=data["shots"]:
                raise RuntimeError("Package, setting, capture or campaign mismatch")
            fixed=a.route not in ("frontdesk","gallery")
            if result["fixed"]!=fixed or result["timescale"]!=1 or result["ticks"]>result["wall_ms"]*.061+6:
                raise ValueError("The private observation clock exceeded the recorded wall time")
            if any(s["low"]!=(preset=="low") for s in result["shots"].values()):
                raise ValueError("Graphics preset drift across travel")
            receipt=dict(**launch_record,**data)
            hotel.write(target/"receipt.json",receipt)
            media["audit"](target,digest)
            results[preset]=receipt
            hotel.write(manifest,summary)
            print("PASS",preset,a.route,data["shots"],"stills",digest,flush=True)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--build",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    p.add_argument("--route",choices=tuple(BUDGETS),required=True)
    p.add_argument("--preset",choices=("both","normal","low"),default="both")
    p.add_argument("--fps",type=int,choices=range(8,31),default=15)
    run(p.parse_args())
