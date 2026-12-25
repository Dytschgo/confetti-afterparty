"""Private C07 Express. Compose the existing guarded observers without changing C06."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys
import tempfile
import uuid

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE.parent))
import train_input_check as legacy


def once(source, old, new):
    if source.count(old) != 1:
        raise RuntimeError(f"Observer changed, inspect anchor {old!r}")
    return source.replace(old, new)


def observer(seated):
    base = HERE / "collector-train.gd.txt" if seated else ROOT / "verify/train_motion_probe.gd"
    source = base.read_text(encoding="utf8")
    check = '''\tvar argv := OS.get_cmdline_user_args()
\tif argv.size()<2 or not argv[0].is_absolute_path() or argv[1]!="--save-dir="+argv[0]+"/shift" or DirAccess.dir_exists_absolute(argv[0]+"/shift"):
\t\tget_tree().quit(2)
\t\treturn
'''
    source = once(source, "func run() -> void:\n", "func run() -> void:\n"+check)
    actor, cls = ("rig", "SeatedGame") if seated else ("game", "Game")
    start = source.index('\tget_tree().set_meta("tour_settings"')
    end = source.index('\treport["load"]["stage_ready"]', start)
    source = source[:start] + f'''\treport["load"]["game_start"] = Time.get_ticks_usec()
\t{actor} = {cls}.new()
\tif not _attach(get_tree(),{actor},low,out+"/isolated",{str(seated).lower()}):
\t\t_fail("Expected fresh connected Motor XI")
\t\treturn
''' + source[end:]
    source = once(source, '\treport["picked"] = picked', f'''\tif {actor}.journey.kit.count != picked:
\t\t_fail("Connected bin mismatch")
\t\treturn
\treport["picked"] = picked''')
    if seated:
        for old, new in (
            ("or (meter and tick < limit)", "or tick < limit"),
            ("(pulses+1)*6", "_deadline(pulses+1)"),
            ("input_tick!=pulses*6", "input_tick!=_deadline(pulses)"),
            ("limit/6 if sweep", "ceili(limit/(HZ*rig.tour.sweep_interval())-0.000001) if sweep"),
            ('"tick":tick,"speed":ride.speed', '"tick_start":tick_start,"tick":tick,"speed":ride.speed'),
            ("\t\t\t_tick(pose,tick)", '''\t\t\t_tick(pose,tick)
\t\t\tif rig.sweeping_last_tick != sweep or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) != sweep:
\t\t\t\treturn _fail("Collector hold interrupted")'''),
        ):
            source = once(source, old, new)
    return source+"\n"+(HERE / "connected-train.gd.txt").read_text(encoding="utf8")


def schedule():
    # Independently replay fractional cooldown, including charge reset on first hold.
    result = []
    dt = 1/60
    interval = max(.060, .19/(1+.34*4+.10*11))
    cooldown = 0
    for tick in range(558):
        cooldown -= dt
        if cooldown <= 1e-6:
            result.append(tick)
            cooldown = interval + (max(-dt, min(0, cooldown)) if tick else 0)
    return result


def validate(trace, report):
    held = "collector_hz" in report
    c = report.get("connected", {})
    kit = c.get("levels", {})
    if not (c.get("staged") is True and c.get("room") == 10 and c.get("seed") == 5675
            and c.get("interval") == .06 and c.get("capacity") == 51200000
            and c.get("protocol") == ("held-left" if held else "scheduled-alt")
            and all(kit.get(k) == v for k,v in dict(vacuum=1,motor=11,wide=4,speed=4,bag=4).items())
            and not report.get("empty_viewport") and not report.get("inject_drift")):
        raise RuntimeError("Wrong connected staging")
    if not held:
        if report.get("drive_hz") != 60:
            raise RuntimeError("Missing scheduled drive")
        return dict(legacy.validate(trace, report), protocol="scheduled-alt")
    if report["collector_hz"] != 60 or not report["boarded"] or report.get("save_window"):
        raise RuntimeError("Wrong collector mode")
    deadlines = schedule()
    starts = []
    offset = picked = 0
    for pose in ("standing","walking","sweep"):
        summary = report[pose]
        events = deadlines if pose == "sweep" else []
        elapsed = tick = pulses = wraps = 0
        for frame in range(summary["frames"]):
            row = trace[offset]
            offset += 1
            label = f"{pose}[{frame}]"
            if row["pose"] != pose or row["frame"] != frame or (elapsed >= legacy.WINDOW_US and tick == 558):
                raise RuntimeError(f"{label}: order/window")
            span = legacy._us(row,"ms",label)
            phases = [legacy._us(row,key,label) for key in legacy.PHASES]
            cost = legacy._us(row,"pulse_ms",label)
            if not span or span != sum(phases) or cost > phases[1]:
                raise RuntimeError(f"{label}: phase budget")
            end = min(558, 1+elapsed*60//1000000)
            if pulses+1 < len(events):
                end = min(end, events[pulses+1])
            if (row["tick_start"], row["tick"]) != (tick, end):
                raise RuntimeError(f"{label}: tick coverage")
            expected = events[pulses] if pulses < len(events) and events[pulses] < end else -1
            if row["input_tick"] != expected:
                raise RuntimeError(f"{label}: expected held tick {expected}")
            if type(row["taken"]) is not int or row["taken"] < 0:
                raise RuntimeError(f"{label}: pickup count")
            if expected >= 0:
                starts.append(elapsed)
                pulses += 1
                picked += row["taken"]
            elif cost or row["taken"]:
                raise RuntimeError(f"{label}: unscheduled pickup")
            tick = end
            elapsed += span
            wraps += int(row["wrap"])
        if (elapsed < legacy.WINDOW_US or wraps < 3 or tick != 558 or tick != summary["ticks"]
                or pulses != len(events) or pulses != summary["pulses"]):
            raise RuntimeError(f"{pose}: incomplete")
    if offset != len(trace) or not picked or picked != report["picked"] or picked+report["remaining"] != 100000000:
        raise RuntimeError("Collector ledger mismatch")
    gaps = [b-a for a,b in zip(starts, starts[1:])]
    return dict(mode="connected-collector",protocol="held-left",attempts=len(starts),picked=picked,
                interval_us=60000,dispatch_frame_gap_us=[min(gaps),max(gaps)])


def self_check():
    # Independent exact-grid fixture, no hardware or wall-clock sampling.
    report = dict(connected=dict(staged=True,room=10,seed=5675,interval=.06,capacity=51200000,
                  protocol="held-left",levels=dict(vacuum=1,motor=11,wide=4,speed=4,bag=4)),
                  collector_hz=60, boarded=True,picked=155,remaining=99999845)
    ticks = {(i*18+4)//5 for i in range(155)}
    rows = []
    for pose in ("standing","walking","sweep"):
        sweep = pose=="sweep"
        report[pose] = dict(frames=558,ticks=558,pulses=155 if sweep else 0)
        last = 0
        for t in range(558):
            now = ((t+1)*1000000+59)//60
            due = sweep and t in ticks
            rows.append(dict(pose=pose,frame=t,tick_start=t,tick=t+1,ms=(now-last)/1000,
                probe_ms=0,sim_ms=1,wait_process_ms=0,update_ms=0,submit_ms=(now-last-1000)/1000,
                input_tick=t if due else -1,taken=int(due),pulse_ms=.5 if due else 0,wrap=t in (100,267,434)))
            last = now
    validate(rows,report)
    for index, change in [(4,dict(input_tick=6)),(7,dict(tick=9)),(1,dict(taken=1)),(0,dict(ms=17))]:
        bad = rows.copy()
        bad[-558+index] = dict(bad[-558+index],**change)
        try:
            validate(bad,report)
        except RuntimeError:
            continue
        raise RuntimeError(f"Fault accepted {change}")
    print("Synthetic connected cadence PASS, four corruptions rejected")


def table(args):
    # Use unchanged receipt and hash checks. Only the protocol and pulse count differ.
    source = (HERE / "train-table.py").read_text(encoding="utf8")
    source = once(source,"train_input_check.validate(trace,train)","validate(trace,train)")
    source = once(source, 'else 93),folder)', 'else (155 if receipt["collector"] else 93)),folder)')
    source = once(source,'require(len(kind)<=1',"""if receipt["collector"] and train["game_pacing"]:
        kind = ["collector_pacing"]
    require(len(kind)<=1""")
    source = once(source,'if name in ("foot","game_pacing","collector"):','if name in ("foot","game_pacing","collector","collector_pacing"):')
    source = once(source,'mode=name,','mode="connected-"+name,protocol=train["connected"]["protocol"],')
    source = once(source,'{"foot","collector"}','{"connected-foot","connected-collector"}')
    sys.argv[1:] = args
    ns = dict(__file__=str(HERE/"train-table.py"),__name__="connected_table",validate=validate)
    exec(compile(source,ns["__file__"],"exec"),ns)
    ns["main"]()


def main():
    if sys.argv[1:2] == ["--table"]:
        return table(sys.argv[2:])
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("package",nargs="?",type=Path)
    ap.add_argument("--sha256")
    ap.add_argument("--preset",choices=("normal","low","both"),default="both")
    ap.add_argument("--mode",choices=("collector","foot","paired"),default="collector")
    ap.add_argument("--game-pacing",action="store_true")
    ap.add_argument("--prepare-only",action="store_true")
    args = ap.parse_args()
    self_check()
    out = ROOT/"evidence"/("connected-train-"+uuid.uuid4().hex[:12])
    if args.prepare_only:
        out.mkdir(parents=True)
        for seated, name in ((True,"collector_train.gd"),(False,"foot.gd")):
            (out/name).write_text(observer(seated),encoding="utf8")
        shutil.copyfile(HERE/"connected-train.logic.txt",out/"logic.gd")
        print(out)
        return
    if not args.package or not args.sha256 or (args.mode=="paired" and args.game_pacing):
        ap.error("Need package and --sha256. Paired requires capped pacing.")
    bench = runpy.run_path(str(HERE.parent/"benchmark-tour.py"))
    digest = bench["sha"](args.package)
    if digest != args.sha256.upper():
        ap.error("Candidate SHA-256 mismatch")
    seated = args.mode=="collector"
    out.mkdir(parents=True)
    print(out,flush=True)
    with tempfile.TemporaryDirectory(prefix="ConnectedTrain-") as tmp:
        home = Path(tmp)
        shutil.copyfile(args.package,home/"Test.exe")
        probe = home/("collector_train.gd" if seated else "verify/train_motion_probe.gd")
        probe.parent.mkdir(exist_ok=True)
        probe.write_text(observer(seated),encoding="utf8")
        shutil.copyfile(probe,out/"probe.gd.txt")
        (out/"probe.sha256").write_text(bench["sha"](probe))
        (out/"connected.sha256").write_text(bench["sha"](Path(__file__)))
        (home/"override.cfg").write_text(
            '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
            f'[autoload]\nProbe="{probe.as_posix()}"\n'
            '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n',encoding="utf8")
        # Inject only the external observer directory and cadence verifier into
        # this private runpy instance. Preserve launcher, timers and watchdogs.
        run = bench["run"]
        run.__globals__.update(d=home/"scripts",validate=validate)
        previous = None
        for preset,label in (("normal","1920x1080"),("low","1280x720-low")):
            if args.preset not in (preset,"both"):
                continue
            run(home,out,digest,label,train=True,paired=args.mode=="paired",game_pacing=args.game_pacing)
            if seated:
                runpy.run_path(str(HERE/"collector-train.py"))["summarize"](out/label)
            if seated or args.mode=="paired":
                rows = json.loads((out/label/"trace.json").read_text())
                replay = [(r["input_tick"],r["taken"]) for r in rows if r["input_tick"] >= 0]
                if previous is not None and previous != replay:
                    raise RuntimeError("Preset pickup divergence")
                previous = replay


if __name__ == "__main__":
    main()
