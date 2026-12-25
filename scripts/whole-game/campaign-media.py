"""Reconcile C07 private captures on a shared wall clock. No game or audio playback."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import sys
from bisect import bisect_left

SIZE = {"normal": (1920, 1080), "low": (1280, 720)}
ACTORS = {"c06": ("c06-floor",), "c06-resume": ("c06-floor",), "journey": ("campaign-tour", "floor-walk"), "frontdesk": (), "hotel": (), "gallery": (), "cashier": (), "hand": (),
          **{x: ("campaign-side",) for x in ("clock", "annex", "tide", "coach")},
          **{x: ("campaign-perks",) for x in ("garden", "restart", "shipment")},
          **{x: ("campaign-machines", "campaign-side") for x in ("arena", "aurora", "forge")}}
US = 1_000_000


def need(condition, reason):
    if not condition:
        raise ValueError(reason)


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def write(path, obj):
    with path.open("x", encoding="utf-8") as f:
        json.dump(obj, f, indent=2, ensure_ascii=False, allow_nan=False)


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def dimensions(data, png):
    if png:
        need(data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR") and data.endswith(b"IEND\xaeB\x60\x82"), "PNG incomplete")
        return struct.unpack_from(">II", data, 16)
    need(data.startswith(b"\xff\xd8") and data.endswith(b"\xff\xd9"), "JPEG incomplete")
    i = 2
    while i + 9 < len(data) and data[i] == 255:
        length = int.from_bytes(data[i+2:i+4], "big")
        need(length >= 2 and i + 2 + length <= len(data), "JPEG segment")
        if data[i+1] in (192, 193, 194):
            return struct.unpack_from(">HH", data, i+5)[::-1]
        i += 2 + length
    raise ValueError("missing JPEG frame header")


def image_hash(folder, frames, shots, size):
    names = {f"{i:06d}.jpg" for i in range(len(frames))} | {f"{s}.png" for s in shots}
    actual = {p.name for p in folder.iterdir() if p.suffix.lower() in (".png", ".jpg", ".jpeg")}
    if actual != names:
        missing, extra = names-actual, actual-names
        raise ValueError(f"Capture images missing {len(missing)} {sorted(missing)[:5]}, "
                         f"extra {len(extra)} {sorted(extra)[:5]}")
    digest = hashlib.sha256()
    for name in sorted(names):
        raw = (folder / name).read_bytes()
        need(dimensions(raw, name.endswith(".png")) == size, "viewport mismatch " + name)
        digest.update(name.encode() + b"\0" + hashlib.sha256(raw).digest())
    return digest.hexdigest()


def pace(game, start, end):
    ticks, fixed = game["ticks"], game["fixed"]
    spans = game["seconds"]
    need(ticks > 0 and [t for t, _ in spans] == list(range(60, ticks+1, 60)), "missing simulation second")
    last = start
    ratios = []
    for tick, at in spans:
        need(last < at <= end, "simulation second outside route")
        ratios.append(US / (at - last))
        last = at
    overall = ticks * US / (60 * (end - start))
    slow = [i+1 for i, speed in enumerate(ratios) if speed < .90]
    fast = [i+1 for i, speed in enumerate(ratios) if speed > 1.10]
    need(ticks <= (end-start)*.000061 + 7, "simulation outpaced capture")
    eligible = fixed and bool(ratios) and .98 <= overall <= 1.02 and not fast and not slow
    return dict(scope="assisted simulation only", fixed=fixed, eligible=eligible,
                overall_ratio=overall, ratio_per_60_ticks=ratios, slow_seconds=slow, fast_seconds=fast,
                limits=dict(overall=[.98, 1.02], per_60_ticks=[.90, 1.10]))


def linear_clock_report(cap, cfg):
    """Raw and scaled offset at the last recorded draw in each six-second bin."""
    wall, samples, rate = cap["wall_us"], cap["samples"], cap["rate"]
    drift = samples / rate - wall / US
    limit = max(.20, .005 * wall / US)
    prev_time, prev_sample = -US, 0
    residual, repeats = 0., 0
    windows = {}
    for i, (at, sample) in enumerate(cap["frames"]):
        need(0 <= at <= wall and at-prev_time >= US // cfg["fps"] and prev_sample <= sample <= samples,
             "invalid frame clock " + str(i))
        delta = (sample - at * samples / wall) / rate
        residual = max(residual, abs(delta))
        bucket = at // (6 * US)
        peak = max(abs(delta), windows.get(bucket, {}).get("peak_abs_s", 0.))
        windows[bucket] = dict(bin_s=bucket*6, draw_us=at, sample=sample, raw_s=sample/rate-at/US,
                               scaled_s=delta, peak_abs_s=peak)
        repeats += int(i > 0 and sample == prev_sample)
        prev_time, prev_sample = at, sample
    return dict(wall_us=wall, equal_sample_intervals=repeats, audio_minus_wall_s=drift,
                audio_drift_ratio=drift*US/wall, max_audio_residual_s=residual,
                audio_limits_s=dict(total=limit, residual=.25), six_second_residuals=list(windows.values()),
                within_bounds=abs(drift) <= limit and residual <= .25)


# The private Dummy driver publishes whole blocks. Several adjacent draws
# can see the same sample count. Fit a slow clock, never an individual draw.
CLOCK_POLICY = "draw-median-30-v1"


def sample_at(cap, anchors, at):
    """Master sample position for an observer wall timestamp, before rounding."""
    wall, total = cap["wall_us"], cap["samples"]
    need(0 <= at <= wall, "timestamp outside capture")
    if not anchors:
        return at * total / wall
    j = min(len(anchors)-1, max(1, bisect_left(anchors, [at])))
    t, s = anchors[j-1]
    t1, s1 = anchors[j]
    return s + (at-t) * (s1-s) / (t1-t)


def fit_clock(cap, linear):
    """A continuous wall-to-Master map. Neither PCM nor JPEG sequence changes."""
    from statistics import median
    wall, total, rate = cap["wall_us"], cap["samples"], cap["rate"]
    bins = {}
    for t, sample in cap["frames"]:
        bins.setdefault(t // (30*US), []).append((t, sample - t*total/wall))
    anchors = [[0, 0]]
    for key, points in bins.items():
        # A stretch of missing draws must not turn into a locally elastic clock.
        t = median([p[0] for p in points])
        if t <= US or t >= wall-US or len(points) < 10:
            continue
        anchors.append([t, t*total/wall + median([p[1] for p in points])])
    anchors.append([wall, total])
    slopes = [(s1-s)*US/(rate*(t1-t)) for (t,s),(t1,s1) in zip(anchors, anchors[1:])]
    peak = 0.
    per_bin = {}
    for t, sample in cap["frames"]:
        error = abs(sample - sample_at(cap, anchors, t))/rate
        peak = max(peak, error)
        k = t // (6*US)
        per_bin[k] = max(error, per_bin.get(k, 0.))
    # Reject jagged local speed changes even if an interpolation fits the observations.
    reliable = (min(slopes) >= .99 and max(slopes) <= 1.01
                and max(t1-t for (t,_),(t1,_) in zip(anchors, anchors[1:])) <= 45*US)
    return dict(method=CLOCK_POLICY, anchors=anchors, min_rate_ratio=min(slopes),
                max_rate_ratio=max(slopes), stable=bool(reliable), max_residual_s=peak,
                six_second_peaks_s=[[k*6,v] for k,v in per_bin.items()],
                uncorrected_peak_s=linear["max_audio_residual_s"],
                uncorrected_within_bounds=linear["within_bounds"])


def clock_report(cap, cfg):
    report = linear_clock_report(cap, cfg)
    policy = cfg.get("clock_policy")
    if not policy:
        return report
    need(policy == CLOCK_POLICY, "unknown capture clock policy")
    # Short recordings keep the original exact PTS and chapter calculations.
    if cap["wall_us"] < 120*US or report["max_audio_residual_s"] < .12:
        return report
    fit = fit_clock(cap, report)
    report["alignment"] = fit
    limits = report["audio_limits_s"]
    report["max_audio_residual_s"] = fit["max_residual_s"]
    report["within_bounds"] = (fit["stable"] and abs(report["audio_minus_wall_s"]) <= limits["total"]
                               and fit["max_residual_s"] <= limits["residual"])
    return report


def frame_pts(cap, anchors=None):
    length = round(1000 * cap["samples"] / cap["rate"])
    if anchors:
        pts = [round(sample_at(cap, anchors, at)*1000/cap["rate"]) for at, _ in cap["frames"]]
    else:
        pts = [round(at * length / cap["wall_us"]) for at, _ in cap["frames"]]
    # Back-hold the first JPEG to zero; coverage() records its real delay.
    pts[0] = 0
    pts[-1] = min(pts[-1], length-1)
    return pts


def coverage(times, markers, wall):
    """Observer microseconds, before MP4 rounding or linear clock correction."""
    limit = 250_000
    chapters, gaps = [], []
    for i, (title, tick, at, _) in enumerate(markers):
        stop = markers[i+1][2] if i+1 < len(markers) else wall
        first = bisect_left(times, at)
        past = bisect_left(times, stop, first) if i+1 < len(markers) else len(times)
        delay = times[first] - at if first < len(times) else None
        chapters.append(dict(title=title, tick=tick, start_us=at, end_us=stop,
                             next_draw_delay_us=delay, first_in_chapter=first if first < past else None,
                             sampled_frames=past-first, missing=first == past,
                             delayed=delay is not None and delay > limit))

    # The encoder extends JPEG 0 back to zero. The opening gap and
    # the following interval can together cause a long first hold.
    for i, at in enumerate(times):
        end = times[i+1] if i+1 < len(times) else wall
        start = at if i else 0
        if end - start > limit:
            gaps.append(dict(frame=i, start_us=start, draw_us=at, end_us=end,
                             duration_us=end-start, opening=i == 0, closing=i == len(times)-1))
    return dict(limit_us=limit, opening_unsampled_us=times[0], closing_unsampled_us=wall-times[-1],
                chapters=chapters, long_holds=gaps)


def journal_evidence(folder, cap, proof=None):
    # The line-by-line observer is an independently flushed copy of each
    # frame's timestamp and sample head. It cannot replace capture.json.
    launch, journal = folder / "launch.json", folder / "draw-clock.jsonl"
    fields = ("preset", "route", "sha256", "revision", "probe", "observer", "actors",
              "private_desktop", "foreground_samples", "clip_same", "exit")
    need(launch.is_file() and journal.is_file(), "missing private launch or draw journal")
    first = read(launch)
    need(set(first) == set(fields), "incomplete launch manifest")
    if proof is not None:
        need(first == {k:proof[k] for k in fields}, "launch identity mismatch")
    with journal.open(encoding="utf-8") as f:
        for i, pair in enumerate(cap["frames"]):
            line = f.readline()
            need(line and json.loads(line) == [i,*pair], "draw journal mismatch " + str(i))
        need(not f.readline(), "extra draw journal row")
    return {p.name:sha(p) for p in (launch, journal)}


def reconcile(folder, route, preset):
    folder = Path(folder)
    need(route in ACTORS and folder.name == route and folder.parent.name == preset, "route/preset path")
    cap, game, cfg = [read(folder / (n + ".json")) for n in ("capture", "campaign", "observer")]
    log = (folder / "godot.log").read_text(encoding="utf-8", errors="replace")
    need("ERROR:" not in log and f"{route.upper()} PASS {game['ticks']}" in log.splitlines(), "missing clean route pass")
    need(game["pass"] and game["route"] == route and game["low"] == (preset == "low")
         and game["assisted"] and game["timescale"] == 1 and game["fixed"] == (route not in ("gallery", "frontdesk"))
         and game["staged"] == (route not in ("journey", "hotel", "c06", "c06-resume")), "campaign contract")
    need(cap["exported"] and cap["driver"] == "Dummy" and not cap["fault"] and not cap["dropped"], "capture fault")
    frames, rate, samples, wall = cap["frames"], int(cap["rate"]), cap["samples"], cap["wall_us"]
    need(frames and 8 <= cfg["fps"] <= 30 and rate == cap["rate"] and rate > 0 and samples > 0, "capture parameters")
    start = game["started_us"] - cap["started_us"]
    end = game["ended_us"] - cap["started_us"]
    need(0 <= start < end <= wall and abs(game["wall_ms"] * 1000 - (end-start)) <= 5000, "campaign clock epoch")
    pacing = pace(game, start, end)
    clocks = clock_report(cap, cfg)
    anchors = clocks.get("alignment", {}).get("anchors")
    need(clocks["within_bounds"], f"PCM drift {clocks['audio_minus_wall_s']:.3f}s, "
         f"peak residual {clocks['max_audio_residual_s']:.3f}s. Inspect with --clock-only")
    pcm = folder / "master.f32"
    need(pcm.stat().st_size == samples * 8, "incomplete stereo PCM")
    digest = hashlib.sha256()
    audible = False
    with pcm.open("rb") as track:
        for block in iter(lambda: track.read(1 << 20), b""):
            digest.update(block)
            if not audible:
                audible = any(math.isfinite(x) and abs(x) > .000001 for x in memoryview(block).cast("f"))
    need(audible, "empty Master mix")

    events, shots = game["events"], game["shots"]
    seconds = [start] + [at for _, at in game["seconds"]] + [end]

    def within_tick_window(tick, at):
        return seconds[tick // 60] <= at <= seconds[tick // 60 + 1]

    tags = re.findall(r"^CHAPTER (.+?) at tick (\d+) wall_ms (\d+)\s*$", log, re.M)
    need(events and len(events) == len(tags) and game["chapters"] == [r[0] for r in tags], "chapter list mismatch")
    times = [t for t, _ in frames]
    markers, chapter_frames = [], []
    last_tick, last_us = 0, start
    for ev, (title, tick, ms) in zip(events, tags):
        at = ev["draw_us"]
        need(title == ev["title"] and ev["tick"] == int(tick) and last_tick <= int(tick) <= game["ticks"]
             and last_us <= at <= end and within_tick_window(int(tick), at)
             and abs(at - start - int(ms)*1000) <= 5000, "chapter mismatch " + title)
        markers.append([title, int(tick), at, round(sample_at(cap, anchors, at))])
        index = bisect_left(times, at)
        chapter_frames.append(index if index < len(times) else None)
        last_tick, last_us = int(tick), at

    logged = re.findall(r"^SNAP ([\w-]+) \((\d+), (\d+)\) (\{.*\})\s*$", log, re.M)
    need(shots and len(shots) == len(logged) == len({row[0] for row in logged}), "shot list mismatch")
    last_tick, last_us = -1, start - 1
    for name, width, height, payload in logged:
        row = shots[name]
        need(row == json.loads(payload) and (int(width), int(height)) == SIZE[preset] and row["low"] == game["low"]
             and last_tick < row["tick"] <= game["ticks"] and last_us < row["draw_us"] <= end
             and within_tick_window(row["tick"], row["draw_us"])
             and 0 <= row["draw_us"] - start - row["ms"]*1000 < 1000, "shot mismatch " + name)
        last_tick, last_us = row["tick"], row["draw_us"]

    hashes = {name: sha(folder / name) for name in ("capture.json", "campaign.json", "observer.json", "godot.log")}
    hashes["master.f32"] = digest.hexdigest()
    hashes["images"] = image_hash(folder, frames, shots, SIZE[preset])
    scripts = {name: sha(folder / (name + ".gd")) for name in ("capture", "observer", *ACTORS[route])}
    visual = coverage(times, markers, wall)
    timeline = dict(schema=2, coverage=visual, clock="observer wall scaled to Master length", pacing=pacing, inputs=hashes, scripts=scripts,
                    first_frame_at_or_after=chapter_frames, **clocks,
                    max_frame_gap_us=max(b-a for a, b in zip([0]+times, times+[wall])))
    if cfg.get("clock_policy"):
        timeline["schema"] = 3
        hashes.update(journal_evidence(folder, cap))
        if anchors:
            timeline["clock"] = "30 s draw medians aligned to the raw Master track"
    facts = dict(frames=len(frames), shots=len(shots), chapters=len(events), rate=rate, samples=samples,
                 dropped=0, duration=samples/rate, audio_drift_ratio=clocks["audio_drift_ratio"],
                 peak_residual_s=clocks["max_audio_residual_s"], pacing_eligible=pacing["eligible"])
    facts.update(long_holds=len(visual["long_holds"]),
                 missing_chapters=sum(c["missing"] for c in visual["chapters"]),
                 delayed_chapters=sum(c["delayed"] for c in visual["chapters"]))
    facts["coverage_complete"] = not (facts["long_holds"] or facts["missing_chapters"] or facts["delayed_chapters"])
    return facts, markers, timeline


def validate(target, route, preset):
    folder = Path(target)
    facts, markers, timeline = reconcile(folder, route, preset)
    write(folder / "markers.json", markers)
    write(folder / "timeline.json", timeline)
    return dict(**facts, timeline_sha256=sha(folder / "timeline.json"))


def audit(target, expected_sha=None):
    folder = Path(target)
    proof = read(folder / "receipt.json")
    facts, markers, timeline = reconcile(folder, proof["route"], proof["preset"])
    need(proof["exit"] == 0 and proof["private_desktop"] and proof["foreground_samples"] > 0 and proof["clip_same"]
         and proof["revision"] and re.fullmatch("[0-9a-fA-F]{64}", proof["sha256"]), "package receipt")
    if expected_sha:
        need(expected_sha.lower() == proof["sha256"].lower(), "package mismatch")
    sources = timeline["scripts"]
    need(proof["probe"].lower() == sources["capture"] and proof["observer"].lower() == sources["observer"]
         and {k: v.lower() for k, v in proof["actors"].items()} ==
         {k: sources[k] for k in ACTORS[proof["route"]]}, "script provenance")
    archived = read(folder / "timeline.json")
    expected = facts.copy()
    if timeline["schema"] == 3:
        need(archived.get("schema") == 3, "incompatible launch schema")
        journal_evidence(folder, read(folder / "capture.json"), proof)
    elif archived.get("schema") == 1:
        # Reproduce original receipts byte-for-field. Report new coverage
        # independently, without claiming the old receipt attested to it.
        timeline.pop("coverage")
        timeline["schema"] = 1
        for key in ("long_holds", "missing_chapters", "delayed_chapters", "coverage_complete"):
            expected.pop(key)
            need(key not in proof, "unexpected legacy coverage")
    need(all(proof[k] == v for k, v in expected.items()) and proof["timeline_sha256"] == sha(folder / "timeline.json")
         and archived == timeline and read(folder / "markers.json") == markers,
         "receipt, timeline or marker mismatch")
    if not facts["coverage_complete"]:
        print(f"REVIEW {folder}: {facts['long_holds']} long holds, {facts['missing_chapters']} chapters "
              f"without draws, {facts['delayed_chapters']} delayed chapter starts", file=sys.stderr)
    return facts


def plan(cap, markers, anchors=None):
    # Keep every source frame. Hold the first image back to zero and the
    # final image to the end of the audio. Always preserve all Master samples.
    length = round(1000 * cap["samples"] / cap["rate"])
    pts = frame_pts(cap, anchors)
    lines = ["ffconcat version 1.0"]
    for i, (start, end) in enumerate(zip(pts, pts[1:] + [length])):
        need(end >= start + 1, "coincident video timestamps")
        lines.extend([f"file '{i:06d}.jpg'", "option framerate 1000", f"duration {(end-start)/1000:.3f}"])
    if length - pts[-1] > 1:
        lines[-1] = f"duration {(length-pts[-1]-1)/1000:.3f}"
        lines.extend([f"file '{len(pts)-1:06d}.jpg'", "option framerate 1000"])
        pts.append(length-1)
    # Events sharing a millisecond remain distinct in JSON, grouped in MP4.
    groups = {}
    chapters = []
    for title, _, _, sample in markers:
        chapters.append([sample/cap["rate"], title])
        groups.setdefault(min(length-1, round(sample*1000/cap["rate"])), []).append(title)
    # Without a zero chapter, QuickTime's chapter track silently shifts the
    # whole index back by the opening delay. Keep the actual first event.
    if groups and 0 not in groups:
        groups = {0: ["Opening"], **groups}
    index = [[start, " / ".join(titles)] for start, titles in groups.items()]
    meta = [";FFMETADATA1"]
    for (start, titles), end in zip(groups.items(), list(groups)[1:]+[length]):
        escaped = re.sub(r"([\\=;#])", r"\\\1", " / ".join(titles))
        meta.extend(["[CHAPTER]", "TIMEBASE=1/1000", f"START={start}", f"END={end}", "title="+escaped])
    return lines, meta, pts, dict(clock="Master", seconds=cap["samples"]/cap["rate"], chapters=chapters, muxed_ms=index)


def verify_mux(work, flags, pts, chapters, duration):
    def probe(*args):
        return subprocess.check_output(["ffprobe", "-v", "error", *args, "out.mp4"],
                                       cwd=work, timeout=180, creationflags=flags)

    # Integer PTS only, no audio packets or per-packet JSON dictionaries.
    packets = probe("-select_streams", "v:0", "-show_entries", "packet=pts", "-of", "default=nk=1:nw=1")
    need(sorted(map(int, packets.splitlines())) == pts, "muxed frame times")
    actual = json.loads(probe("-show_entries",
                              "stream=codec_type,duration:chapter=start_time,end_time:chapter_tags=title",
                              "-of", "json"))
    labels = [[round(float(c["start_time"]) * 1000), c["tags"]["title"]] for c in actual["chapters"]]
    need(labels == chapters["muxed_ms"], "MP4 chapter labels or clocks")
    ends = [round(float(c["end_time"]) * 1000) for c in actual["chapters"]]
    need(ends == [c[0] for c in labels[1:]] + [round(duration * 1000)], "MP4 chapter ends")
    for kind in ("video", "audio"):
        need(any(row["codec_type"] == kind and abs(float(row["duration"])-duration) < .05
                 for row in actual["streams"]), "muxed duration " + kind)


def encode(target, expected_sha=None):
    folder = Path(target).resolve()
    facts = audit(folder, expected_sha)
    video = folder / (folder.name + ".mp4")
    need(not video.exists() and not (folder / "chapters.json").exists(), "refusing overwrite")
    anchors = read(folder / "timeline.json").get("alignment", {}).get("anchors")
    lines, meta, pts, chapters = plan(read(folder / "capture.json"), read(folder / "markers.json"), anchors)
    chapters["coverage_complete"] = facts["coverage_complete"]
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    with tempfile.TemporaryDirectory(dir=folder, prefix="c07-encode-") as tmp:
        work = Path(tmp)
        # Virtual concat paths resolve relative to the list file.
        (work / "frames.txt").write_text("\n".join(s.replace("file '", "file '../") for s in lines)+"\n", encoding="ascii")
        (work / "meta.txt").write_text("\n".join(meta)+"\n", encoding="utf8")
        cmd = ["ffmpeg", "-nostdin", "-loglevel", "error", "-n", "-f", "concat", "-safe", "0", "-i", "frames.txt",
               "-f", "ffmetadata", "-i", "meta.txt", "-f", "f32le", "-ar", str(facts["rate"]), "-ac", "2",
               "-i", "../master.f32", "-map", "0:v", "-map", "2:a", "-map_chapters", "1", "-fps_mode", "vfr",
               "-enc_time_base:v", "1:1000", "-video_track_timescale", "1000", "-c:v", "libx264", "-preset", "veryfast",
               "-crf", "18", "-pix_fmt", "yuv420p", "-threads", "4", "-c:a", "aac", "-b:a", "192k",
               "-movflags", "+faststart", "out.mp4"]
        subprocess.run(cmd, cwd=work, timeout=7200, check=True, creationflags=flags)
        verify_mux(work, flags, pts, chapters, facts["duration"])
        (work / "out.mp4").rename(video)
        write(folder / "chapters.json", chapters)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("target", type=Path)
    cli.add_argument("--sha256")
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--encode", action="store_true")
    mode.add_argument("--clock-only", action="store_true")
    args = cli.parse_args()
    if args.clock_only:
        print(json.dumps(clock_report(read(args.target/"capture.json"), read(args.target/"observer.json")), indent=2))
    elif args.encode:
        encode(args.target, args.sha256)
    else:
        print(audit(args.target, args.sha256))
