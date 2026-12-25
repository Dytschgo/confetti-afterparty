"""Run the fixed Grand Tour sweep or real-time train on a private Windows desktop with Dummy audio."""
import argparse, tempfile, shutil
import ctypes as c, ctypes.wintypes as w, subprocess, time, json, sys, pathlib, uuid, hashlib
from train_input_check import validate
from train_tail import summarize

d = pathlib.Path(__file__).resolve().parent
u = c.WinDLL('user32', use_last_error=True)
k = c.WinDLL('kernel32', use_last_error=True)

class SI(c.Structure):
    _fields_ = [('cb', w.DWORD), ('reserved', w.LPWSTR), ('desktop', w.LPWSTR), ('title', w.LPWSTR)] + [(x, w.DWORD) for x in 'x y width height xcount ycount fill flags'.split()] + [('show', w.WORD), ('size', w.WORD), ('extra', w.LPVOID), ('stdin', w.HANDLE), ('stdout', w.HANDLE), ('stderr', w.HANDLE)]

class PI(c.Structure):
    _fields_ = [('proc', w.HANDLE), ('thread', w.HANDLE), ('pid', w.DWORD), ('tid', w.DWORD)]

def func(dll, name, rest, *args):
    f = getattr(dll, name)
    f.restype = rest
    f.argtypes = args
    return f
desk = func(u, 'CreateDesktopW', w.HANDLE, w.LPCWSTR, w.LPCWSTR, w.LPVOID, w.DWORD, w.DWORD, w.LPVOID)
close = func(u, 'CloseDesktop', w.BOOL, w.HANDLE)
release = func(k, 'CloseHandle', w.BOOL, w.HANDLE)
create = func(k, 'CreateProcessW', w.BOOL, w.LPCWSTR, w.LPWSTR, w.LPVOID, w.LPVOID, w.BOOL, w.DWORD, w.LPVOID, w.LPCWSTR, c.POINTER(SI), c.POINTER(PI))
wait = func(k, 'WaitForSingleObject', w.DWORD, w.HANDLE, w.DWORD)
stop = func(k, 'TerminateProcess', w.BOOL, w.HANDLE, w.UINT)
status = func(k, 'GetExitCodeProcess', w.BOOL, w.HANDLE, c.POINTER(w.DWORD))
system_times = func(k, 'GetSystemTimes', w.BOOL, *([c.POINTER(c.c_uint64)] * 3))

# The harness stays on the caller's desktop. Test.exe is on a separate
# private desktop, so it can never match this title here.
_find_window = func(u, 'FindWindowW', w.HWND, w.LPCWSTR, w.LPCWSTR)


def playtest_open():
    return bool(_find_window(None, 'Confetti Afterparty'))


def require_idle_player():
    if playtest_open():
        raise RuntimeError('Player window active, leaving it undisturbed')
    tasks = subprocess.check_output(
        ['tasklist', '/fi', 'imagename eq ConfettiAfterparty.exe', '/fo', 'csv', '/nh'],
        creationflags=subprocess.CREATE_NO_WINDOW, timeout=10)
    if b'"confettiafterparty.exe"' in tasks.lower():
        raise RuntimeError('Active player session')


def host_cpu():
    """Two-second machine load sample outside the test's lifetime."""
    def snapshot():
        idle, kernel, user = c.c_uint64(), c.c_uint64(), c.c_uint64()
        if not system_times(c.byref(idle), c.byref(kernel), c.byref(user)):
            raise c.WinError(c.get_last_error())
        return idle.value, kernel.value + user.value
    idle, total = snapshot()
    time.sleep(2)
    idle_end, total_end = snapshot()
    if total_end <= total:
        raise RuntimeError("Invalid CPU sample window")
    return round(100 * (1 - (idle_end - idle) / (total_end - total)), 3)

def clip():
    r = w.RECT()
    if not u.GetClipCursor(c.byref(r)):
        raise c.WinError(c.get_last_error())
    return [r.left, r.top, r.right, r.bottom]

def compare_pair(out, report, trace):
    control = [f for f in trace if f["pose"] == "control"]
    sweep = [f for f in trace if f["pose"] == "sweep"]
    if (len(control), len(sweep), report["simulation_hz"]) != (558, 558, 60):
        raise RuntimeError("Incomplete fixed-step pair")
    if report["control"]["pulses"] or report["sweep"]["pulses"] != 93:
        raise RuntimeError("Wrong paired input counts")
    phases = ("ms", "pulse_ms", "sim_ms", "wait_process_ms", "update_ms", "submit_ms")
    crossings = []
    for i, (idle, active) in enumerate(zip(control, sweep)):
        keys = ("eye", "x", "wrap", "step")
        if idle["frame"] != i or active["frame"] != i or any(idle[k] != active[k] for k in keys):
            raise RuntimeError(f"Paired camera or train diverged at frame {i}")
        if idle["taken"] or idle["input_tick"] != -1 or active["input_tick"] != (i if i % 6 == 0 else -1):
            raise RuntimeError(f"Paired input mismatch at frame {i}")
        if active["wrap"]:
            row = dict(frame=i, taken=active["taken"], input_tick=active["input_tick"],
                       control={k: idle[k] for k in phases}, sweep={k: active[k] for k in phases},
                       delta_ms={k: round(active[k] - idle[k], 3) for k in phases})
            crossings.append(row)
            print("Paired crossing", i, "control", idle["ms"], "sweep", active["ms"], "taken", active["taken"])
    if len(crossings) != 3 or crossings[0]["frame"] != 114 or crossings[0]["taken"] <= 0:
        raise RuntimeError("Missing first-crossing pickup or wrong crossing count")
    (out / "paired.json").write_text(json.dumps(dict(
        matched_frames=len(control), simulation_hz=60, crossings=crossings,
        caveat="Control first, untouched pile. Differences include accumulated cleanup and effects, plus frame pacing."
    ), indent=2))


def run(cwd, out, digest, label, train=False, inject_drift=False, uncapped=False, paired=False, legacy=False, no_train=False, empty_viewport=False, six_workers=False, pulse_detail=False, game_pacing=False):
    out = out / label
    out.mkdir()
    exe = cwd / 'Test.exe'
    if digest != sha(exe):
        raise ValueError('Unexpected executable hash')
    if train:
        import train_load
        collector = (cwd / "collector_train.gd").is_file()
        observer = cwd / "collector_train.gd" if collector else d.parent / "verify/train_motion_probe.gd"
        hashes = dict(observer=sha(observer), runner=sha(pathlib.Path(__file__)),
                      helper=sha(pathlib.Path(train_load.__file__)))
        if hashes["observer"] != (out.parent / "probe.sha256").read_text().strip():
            raise ValueError("Observer changed before launch")
        sample = train_load.reader(k)
        memory = []
    cpu_pre = host_cpu() if train else None
    start = SI()
    start.cb = c.sizeof(SI)
    require_idle_player()
    start.desktop = 'TourProbe' + uuid.uuid4().hex
    handle = desk(start.desktop, None, None, 0, 511, None)
    if not handle:
        raise c.WinError(c.get_last_error())
    proc = PI()
    initial = clip()
    try:
        args = [str(exe), '--audio-driver', 'Dummy', '--resolution', label.split('-')[0], '--log-file', str(out / 'godot.log'), '--', out.as_posix(), '--save-dir=' + out.as_posix() + '/shift']
        if inject_drift:
            args.append('--inject-drift')
        if game_pacing:
            args.append('--game-pacing')
        if uncapped:
            args.append('--uncapped')
        if no_train:
            args.append('--no-train')
        if empty_viewport:
            args.append('--empty-viewport')
        if legacy:
            args.append('--legacy-relief')
        if paired:
            args.append('--paired-sweep')
            if pulse_detail:
                args.append('--pulse-detail')
            if six_workers:
                args.append('--six-workers')
        command = c.create_unicode_buffer(subprocess.list2cmdline(args))
        begin = time.monotonic()
        launched = time.perf_counter_ns()
        if not create(str(exe), command, None, None, False, 16384, None, str(cwd), c.byref(start), c.byref(proc)):
            raise c.WinError(c.get_last_error())
        samples = 0
        try:
            if train:
                memory.append(dict(point="created", **sample(proc.proc)))
            while wait(proc.proc, 50) != 0:
                samples += 1
                pid = w.DWORD()
                u.GetWindowThreadProcessId(u.GetForegroundWindow(), c.byref(pid))
                if samples % 5 == 1 and playtest_open():
                    raise RuntimeError('Player started during timing. Discard this probe.')
                if pid.value == proc.pid or clip() != initial or time.monotonic() - begin > 150:
                    raise RuntimeError((pid.value == proc.pid, initial, clip(), time.monotonic() - begin))
                # Piggyback on the existing watchdog. Never query the scene or other PIDs.
                if train and (samples == 1 or samples % 27 == 0):
                    memory.append(dict(point="alive", elapsed_us=(time.perf_counter_ns()-launched)//1000,
                                       **sample(proc.proc)))
            elapsed_us = (time.perf_counter_ns()-launched)//1000
            code = w.DWORD()
            status(proc.proc, c.byref(code))
            receipt = dict(sha256=digest, private_desktop=True, foreground_samples=samples, exit=code.value, clip_same=clip() == initial)
            if train:
                memory.append(dict(point="exited", **sample(proc.proc)))
                receipt["process"] = train_load.process_receipt(elapsed_us, memory)
                receipt.update(scripts_sha256=hashes, uncapped=uncapped, inject_drift=inject_drift,
                               shots=label.endswith("-shots"))
                receipt.update(pulse_detail=pulse_detail, six_workers=six_workers, cpu_pre_pct=cpu_pre, cpu_post_pct=host_cpu(), fps_cap=None if game_pacing else (0 if uncapped else 60), game_pacing=game_pacing,
                               no_train=no_train, empty_viewport=empty_viewport)
            (out / 'receipt.json').write_text(json.dumps(receipt))
            if not game_pacing:
                print(label, receipt)
            if not samples or not receipt['clip_same']:
                raise RuntimeError(receipt)
            if train:
                log = (out / "godot.log").read_text(encoding="utf-8", errors="replace")
                if "ERROR:" in log:
                    raise RuntimeError(f"Train probe logged engine errors in {out}")
            if inject_drift:
                if code.value == 7 and "Train reflection mismatch" in log:
                    print("Detected planted train reflection mismatch", file=sys.stderr)
                    raise SystemExit(7)
                raise RuntimeError(f"Planted drift was not detected for the expected reason: {receipt}")
            if code.value:
                raise RuntimeError(receipt)
            if train:
                report = json.loads((out / "train.json").read_text())
                trace = json.loads((out / "trace.json").read_text())
                if sha(observer) != hashes["observer"]:
                    raise RuntimeError("Observer changed during run")
                receipt.update(train_load.measurement(report, trace, elapsed_us, label, paired, collector))
                (out / "receipt.json").write_text(json.dumps(receipt))
                if report.get("game_pacing", False) != game_pacing:
                    raise RuntimeError("Wrong frame pacing mode")
                if game_pacing:
                    receipt.update(fps_cap=report["fps_cap"], vsync_mode=report["vsync_mode"])
                    print(label, receipt)
                    (out / "receipt.json").write_text(json.dumps(receipt))
                if receipt["fps_cap"] != report["fps_cap"]:
                    raise RuntimeError("Train frame-rate setting mismatch")
                if report["empty_viewport"] != empty_viewport or (empty_viewport and (report["picked"] or report["remaining"])):
                    raise RuntimeError("Empty-viewport control mismatch")
                if report["no_train"] != no_train or (no_train and not report["hidden_train_meshes"]):
                    raise RuntimeError("Train control mode mismatch")
                if sum(frame["taken"] for frame in trace) != report["picked"]:
                    raise RuntimeError("Train pickup trace differs from ledger")
                (out / "cadence.json").write_text(json.dumps(validate(trace, report), indent=2))
                if bool(report.get("pulse_detail")) != pulse_detail:
                    raise RuntimeError("Missing paired sweep detail")
                if six_workers and report.get("worker_limit") != 6:
                    raise RuntimeError("Six-worker comparison requires six active workers")
                poses = ("control", "sweep") if paired else ("standing", "walking", "sweep")
                for pose in poses:
                    row = report[pose]
                    frames = [frame for frame in trace if frame["pose"] == pose]
                    if not frames or len(frames) != row["frames"]:
                        raise RuntimeError(f"Missing frames in {pose}")
                    if empty_viewport:
                        if (row["empty_checks"] != len(frames) or row["pulses"]
                                or sum(f["ms"] for f in frames) < 9299.999
                                or any(f["input_tick"] != -1 or f["taken"] or f["pulse_ms"] for f in frames)):
                            raise RuntimeError(f"Invalid empty viewport window {pose}")
                    elif no_train:
                        if (row["wraps_ms"] or row["distance"] or row["pulses"] != (93 if pose == "sweep" else 0)
                                or sum(f["ms"] for f in frames) < 9299.999
                                or any(f[k] for f in frames for k in ("x", "step", "expected_step", "wrap", "drift"))):
                            raise RuntimeError(f"Invalid no-train control in {pose}")
                    elif sum(frame["wrap"] for frame in frames) < 3:
                        raise RuntimeError(f"Missing train wraps in {pose}")
                    phases = ("probe_ms", "sim_ms", "wait_process_ms", "update_ms", "submit_ms")
                    for frame in frames:
                        if abs(sum(frame[key] for key in phases) - frame["ms"]) > 0.002:
                            raise RuntimeError(f"Invalid timing breakdown in {pose}")
                    print(pose, row)
                if paired:
                    receipt["worker_limit"] = report.get("worker_limit")
                    (out / "receipt.json").write_text(json.dumps(receipt))
                    (out / "tail.json").write_text(json.dumps(summarize(trace, pulse_detail), indent=2))
                    compare_pair(out, report, trace)
                return
            rows = json.loads((out / "results.json").read_text())
            if [row["stage"] for row in rows] != list(range(9)):
                raise RuntimeError("Incomplete results")
        finally:
            if wait(proc.proc, 0) != 0:
                stop(proc.proc, 1)
                wait(proc.proc, 1500)
            release(proc.thread)
            release(proc.proc)
    finally:
        close(handle)

def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest().upper()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=pathlib.Path)
    parser.add_argument("--low", action="store_true")
    parser.add_argument("--shots", action="store_true", help="Capture frames separately from performance runs")
    parser.add_argument("--train", action="store_true", help="Sample real-time Midnight Express motion, separate from the fixed sweep")
    parser.add_argument("--legacy-relief", action="store_true", help="Use pre-tower field heights for fixed sweep comparison")
    parser.add_argument("--pulse-detail", action="store_true", help="Time selection, rebuild and submission in the paired sweep")
    parser.add_argument("--six-workers", action="store_true", help="Cap paired sweep rebuilds at six workers")
    parser.add_argument("--paired-sweep", action="store_true", help="With --train, use a fixed 60 Hz route with and without collection")
    parser.add_argument("--game-pacing", action="store_true", help="Leave startup VSync and frame cap untouched on a real-time train run")
    parser.add_argument("--uncapped", action="store_true", help="Remove the 60 FPS cap for --train (VSync off in both modes)")
    parser.add_argument("--no-train", action="store_true", help="Real-time train control: hide the carriages and freeze deck phase at zero")
    parser.add_argument("--empty-viewport", action="store_true", help="Three windows at the selected frame cap without a game scene, camera or 3D rendering")
    parser.add_argument("--inject-drift", action="store_true", help="Force a Normal train deck mismatch and fail the run")
    args = parser.parse_args()
    if args.game_pacing and (not args.train or args.uncapped or args.paired_sweep or args.inject_drift or args.no_train or args.empty_viewport):
        parser.error("--game-pacing requires a real-time --train run without pacing overrides or controls")
    if args.empty_viewport and (not args.train or args.no_train or args.paired_sweep or args.inject_drift or args.shots):
        parser.error("--empty-viewport requires --train without other controls or shots")
    if args.no_train and (not args.train or args.paired_sweep or args.inject_drift):
        parser.error("--no-train requires --train without --paired-sweep or --inject-drift")
    if args.legacy_relief and args.train:
        parser.error("--legacy-relief is only for the fixed nine-room replay")
    if args.pulse_detail and not args.paired_sweep:
        parser.error("--pulse-detail requires --paired-sweep")
    if args.six_workers and not args.paired_sweep:
        parser.error('--six-workers requires --paired-sweep')
    if args.paired_sweep and not args.train:
        parser.error("--paired-sweep requires --train")
    if args.uncapped and not args.train:
        parser.error("--uncapped requires --train")
    if args.inject_drift and (not args.train or args.low):
        parser.error("--inject-drift requires --train without --low")
    probe = d.parent / "verify" / ("train_motion_probe.gd" if args.train else "tour_sweep_probe.gd")
    target = d.parent / "evidence" / (("train-" if args.train else "sweep-") + uuid.uuid4().hex[:12])
    target.mkdir(parents=True)
    print(target, flush=True)
    label = "1280x720-low" if args.low else "1920x1080"
    if args.legacy_relief:
        label += "-legacy"
    if args.paired_sweep:
        label += "-paired"
    if args.game_pacing:
        label += "-game-pacing"
    if args.uncapped:
        label += "-uncapped"
    if args.no_train:
        label += "-no-train"
    if args.empty_viewport:
        label += "-empty-viewport"
    if args.shots:
        label += "-shots"
    with tempfile.TemporaryDirectory(prefix="TourSweep-") as folder:
        cwd = pathlib.Path(folder)
        digest = sha(args.package)
        shutil.copyfile(args.package, cwd / "Test.exe")
        (cwd / "override.cfg").write_text(
            '[application]\nrun/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"\n'
            f'[autoload]\nProbe="{probe.as_posix()}"\n'
            '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n', encoding="utf-8")
        (target / "probe.sha256").write_text(sha(probe))
        run(cwd, target, digest, label, args.train, args.inject_drift, args.uncapped, args.paired_sweep,
            args.legacy_relief, args.no_train, args.empty_viewport, args.six_workers, args.pulse_detail, args.game_pacing)
