"""Train receipt helpers. No process lookup, tracing, game launch or DLL load at import."""
import ctypes as c
import math


class Counters(c.Structure):
    # Win32 PROCESS_MEMORY_COUNTERS_EX. SIZE_T follows the runner's pointer size.
    _fields_ = [("cb", c.c_uint32), ("faults", c.c_uint32)] + [
        (key, c.c_size_t) for key in (
            "peak_ws", "ws", "peak_paged", "paged", "peak_nonpaged",
            "nonpaged", "pagefile", "peak_commit", "private")]


def reader(kernel):
    read = kernel.K32GetProcessMemoryInfo
    read.argtypes = (c.c_void_p, c.POINTER(Counters), c.c_uint32)
    read.restype = c.c_int32

    def sample(handle):
        info = Counters()
        info.cb = c.sizeof(info)
        if not read(handle, c.byref(info), info.cb):
            return {"error": c.get_last_error()}
        return dict(ws=info.ws, private=info.private,
                    peak_ws=info.peak_ws, peak_commit=info.peak_commit)
    return sample


def process_receipt(duration_us, samples):
    """OS peak counters can survive process exit. Never equate a sampled max with a peak."""
    if type(duration_us) is not int or duration_us <= 0:
        raise ValueError("Invalid runtime")
    def best(name):
        return max((s.get(name, 0) for s in samples), default=0) or None
    last = samples[-1] if samples else {}
    final = bool(last.get("point") == "exited" and not last.get("error")
                 and last.get("peak_ws") and last.get("peak_commit")
                 and last["peak_ws"] == best("peak_ws") and last["peak_commit"] == best("peak_commit"))
    return dict(launch_to_exit_us=duration_us,
                os_peak_working_set_bytes=best("peak_ws"),
                os_peak_commit_bytes=best("peak_commit"),
                sampled_max_private_bytes=best("private"),
                exit_peak_counters_available=final, peaks_are_lower_bounds=not final,
                samples=samples)


def engine_receipt(report, duration_us):
    marks = report["load"]
    empty = report["empty_viewport"]
    keys = ["probe_entry"]
    if not empty:
        keys += ["game_start", "game_ready", "stage_start", "stage_ready"]
    if report.get("pulse_detail"):
        keys += ["replacement_start", "replacement_ready"]
    keys += ["first_draw", "samples_complete"]
    clock = [marks[k] for k in keys]
    if (any(type(t) is not int or t < 0 for t in clock)
            or clock != sorted(clock) or clock[-1] > duration_us or clock[-1] <= clock[-2]):
        raise ValueError("Invalid engine-relative microsecond marks")
    def gap(start, end):
        return marks[end] - marks[start] if start in keys and end in keys else None
    memory = {}
    for label in ("first_draw", "samples_complete"):
        snapshot = {}
        for metric in ("static", "peak_static", "video", "texture", "buffer"):
            n = marks[label + "_bytes"][metric]
            if type(n) is not int or n < 0:
                raise ValueError("Invalid engine memory counter")
            snapshot[metric] = n or None  # Zero can indicate unsupported release counters.
        memory[label] = snapshot
    return dict(engine_to_probe_us=clock[0], initial_game_us=gap("game_start", "game_ready"),
                express_build_including_view_us=gap("stage_start", "stage_ready"),
                engine_to_express_ready_us=marks.get("stage_ready") if not empty else None,
                replacement_view_setup_us=gap("replacement_start", "replacement_ready"),
                ready_to_first_draw_us=gap("stage_ready", "first_draw"),
                engine_to_first_draw_us=marks["first_draw"],
                snapshots_bytes=memory)

def measurement(report, trace, duration_us, label, paired, collector):
    """Cross-check observed dimensions, mode and exact draw windows before writing receipt."""
    engine = engine_receipt(report, duration_us)
    expected = list(map(int, label.split("-")[0].split("x")))
    empty = report["empty_viewport"]
    low = None if empty else "-low" in label
    texture = report["texture_size"]
    if len(texture) != 2 or any(type(x) is not int or x <= 0 for x in texture):
        raise ValueError("Missing viewport texture dimensions")
    if (report["window"] != expected or report["viewport"] != expected
            or report["low"] is not low or not report["gpu"]
            or (report.get("collector_hz") == 60) != collector
            or ("simulation_hz" in report) != paired or not report["route"]
            or (not empty and report["stage"] != 8)):
        raise ValueError("Unexpected train window, quality or route")
    poses = ("control", "sweep") if paired else ("standing", "walking", "sweep")
    phases = {}
    previous = engine["engine_to_first_draw_us"]
    offset = 0
    for pose in poses:
        row = report[pose]
        start, end, count = row["start_us"], row["last_draw_us"], row["frames"]
        if (not all(type(v) is int for v in (start, end, count)) or count < 1
                or not previous <= start < end <= report["load"]["samples_complete"]):
            raise ValueError("Invalid pose clock: " + pose)
        now = start
        gpu = []
        for i, frame in enumerate(trace[offset:offset+count]):
            us = frame["ms"]*1000
            value = frame["gpu_ms"]
            if (frame["pose"] != pose or frame["frame"] != i or not math.isfinite(us)
                    or us <= 0 or abs(us-round(us)) > 1e-5 or not math.isfinite(value) or value < 0
                    or frame.get("start_us", now) != now or frame.get("end_us", now+round(us)) != now+round(us)):
                raise ValueError("Invalid pose frame: " + pose)
            now += round(us)
            gpu.append(value)
        if now != end or len(gpu) != count:
            raise ValueError("Draw interval sum mismatch: " + pose)
        phases[pose] = dict(start_us=start, last_draw_us=end, elapsed_us=end-start, frames=count,
                            viewport_gpu_p95_ms=sorted(gpu)[math.ceil(count*.95)-1] if any(gpu) else None)
        previous, offset = end, offset+count
    if offset != len(trace):
        raise ValueError("Unexpected trailing frames")
    return dict(engine=engine, poses=phases, route=report["route"], stage=report.get("stage"),
                window=report["window"], viewport=report["viewport"], texture_size=texture, low=low, gpu=report["gpu"],
                collector=collector, save_window=report.get("save_window", False),
                paired_sweep=paired, vsync_mode=report["vsync_mode"])
