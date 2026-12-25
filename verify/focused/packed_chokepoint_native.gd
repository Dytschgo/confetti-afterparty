extends "res://verify/focused/packed_chokepoint.gd"
class_name PackedChokepointNativeBenchmark
## Opt-in native benchmark of the recipe 4 fan-settlement frame. It runs the unchanged
## packed_chokepoint.gd proof (all 43 gameplay checks) through the real main scene and draws one
## frame per fixed 60 Hz fan tick, so the settlement tick's relocation is followed by its own frame.
## Launch it only through scripts/verify-packed-chokepoint-native.ps1.
##
## Exported release builds ignore --script. The packaged entry is a runner-written override.cfg
## beside a byte-identical copy of the candidate. It selects this class as the main loop and the
## empty ENTRY scene as the main scene. The default package has no override.cfg (the export
## excludes it), so it always starts main.tscn under a plain SceneTree.
##
## Rehearsal (headless, default runner mode; no window, no GPU):
##   godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_chokepoint_native.gd
##     -- --packed-chokepoint-proof --packed-chokepoint-native --rehearsal --preset=normal --out=<dir> --save-dir=<dir>/save
## Native (runner -Native only; visible no-focus, mouse-passthrough window via override.cfg):
##   godot --audio-driver Dummy --path . --resolution 1920x1080 --script res://verify/focused/packed_chokepoint_native.gd
##     -- --packed-chokepoint-proof --packed-chokepoint-native --native-window --preset=normal --render=1920x1080 --out=<dir> --save-dir=<dir>/save
##
## Gameplay results (proof checks, ticks, hashes) and performance samples are reported in separate
## blocks of result.json. Performance is recorded, not gated: budgets belong to the lead.

const Chokepoint = preload("res://game/buried/packed_chokepoint.gd")
const SCHEMA := "confetti.packed-chokepoint-native/1"
const ENTRY := "res://verify/focused/packed_chokepoint_native_entry.tscn"
const EXPECTED_PROOF_CHECKS := 43
const WARMUP_FRAMES := 120
const AFTER_FRAMES := 120
const WINDOW_FRAMES := 30
const STALL_FLOOR_MS := 33.3
const STALL_FACTOR := 3.0
const PLAYER_EYE := Vector3(0.0, 1.64, 6.4)
const OVERVIEW_EYE := Vector3(0.0, 2.6, 6.4)
const OVERVIEW_TARGET := Vector3(0.0, 0.2, 2.9)

var out_dir := ""
var preset := ""
var native := false
var render := Vector2i.ZERO
var native_checks := []
var report := {}
var perf_replays := []

var _replay := -1
var _segment := ""
var _tick := 0
var _last_usec := 0
var _tick_started := 0
var _frames: Array = []
var _pointer_free := true
var _rebuilds_before := 0
var _uploaded_before := 0

func _initialize() -> void:
	out_dir = Fixture.arg("out")
	preset = Fixture.arg("preset")
	native = Fixture.flag("native-window")
	var size := Fixture.arg("render").split("x")
	if size.size() == 2:
		render = Vector2i(int(size[0]), int(size[1]))
	super._initialize()

func proof_display() -> bool:
	if not Fixture.flag("packed-chokepoint-native") or out_dir.is_empty() or not preset in ["normal", "low"]:
		return false
	# Packaged entry: the only scene beside the proof's own is the empty ENTRY, never a live main.tscn.
	if current_scene != null and current_scene.scene_file_path != ENTRY:
		printerr("packed-chokepoint-native: main scene %s is not the benchmark entry" % current_scene.scene_file_path)
		return false
	# The explicit mode flag must match the display: no silent fallback either way.
	if native:
		# A window requires the runner's no-focus override.cfg, in source and in the package.
		if not ProjectSettings.get_setting("display/window/size/no_focus", false):
			printerr("packed-chokepoint-native: a native window needs the runner's no-focus override.cfg")
			return false
		return DisplayServer.get_name() == "Windows" and not Fixture.flag("rehearsal")
	return DisplayServer.get_name() == "headless" and Fixture.flag("rehearsal")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	report = {"schema": SCHEMA, "mode": "native" if native else "headless-rehearsal", "preset": preset,
		"args": Array(OS.get_cmdline_user_args()), "started_unix": Time.get_unix_time_from_system()}
	report.runtime = {"exported": OS.has_feature("template"), "debug_build": OS.is_debug_build(),
		"executable": OS.get_executable_path(), "entry_scene": current_scene.scene_file_path if current_scene else "",
		"main_loop_type": ProjectSettings.get_setting("application/run/main_loop_type", ""),
		"main_scene": ProjectSettings.get_setting("application/run/main_scene", "")}
	if native:
		# Window isolation before anything heavy is built. override.cfg already started it unfocused.
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		if render != Vector2i.ZERO and DisplayServer.window_get_size() != render:
			DisplayServer.window_set_size(render)
		for i in 5:
			await process_frame
		FileAccess.open(out_dir.path_join("window-ready"), FileAccess.WRITE).store_string(str(OS.get_process_id()))
		_native_check(DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS), "window started with no_focus")
		_native_check(DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH), "window is mouse passthrough")
		_native_check(DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED, "vsync disabled for uncapped frame intervals")
		_native_check(render == Vector2i.ZERO or (root.size == render and DisplayServer.window_get_size() == render),
			"window and root viewport are %s (got %s, %s)" % [render, DisplayServer.window_get_size(), root.size])
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	report.window = {"display": DisplayServer.get_name(), "window_size": DisplayServer.window_get_size(), "root_size": root.size}
	report.hardware = {"adapter": RenderingServer.get_video_adapter_name(), "vendor": RenderingServer.get_video_adapter_vendor(),
		"api": RenderingServer.get_video_adapter_api_version(), "renderer_method": RenderingServer.get_current_rendering_method(),
		"renderer_driver": RenderingServer.get_current_rendering_driver_name(), "processor": OS.get_processor_name(),
		"engine": Engine.get_version_info().string}
	_native_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "pointer is free at start")
	# The headless dummy rasterizer never emits frame_post_draw; rehearsal samples each process step.
	_frame_signal().connect(_on_post_draw)
	await super.run()

func _frame_signal() -> Signal:
	return RenderingServer.frame_post_draw if native else process_frame

func _native_check(condition: bool, label: String) -> bool:
	native_checks.append({"label": label, "pass": condition})
	print("%s: native %s" % ["PASS" if condition else "FAIL", label])
	return condition

## Runs inside the proof's fan loop. Tick 0 is before the first tick: warm up and snap. Each later
## tick draws exactly one frame. The opening tick also draws the after window from the settled state.
func fan_frame(tick: int, open: bool) -> void:
	var view: View = game.packed_view
	if tick == 0:
		_replay += 1
		_frames = []
		_apply_preset_rendering(view.low)
		_rebuilds_before = view.stats.rebuilds
		_uploaded_before = view.stats.uploaded_bytes
		perf_replays.append({"replay": _replay, "preset": "low" if view.low else "normal",
			"measured": (preset == "low") == view.low, "memory_before_fan": _memory(), "visibility_before": _visibility(view, false)})
		_segment = "warmup"
		for i in WARMUP_FRAMES:
			_tick = 0
			await process_frame
		_segment = ""
		await _snap("before")
		# Return from a process step, so each later tick is drawn by the frame that follows it.
		await process_frame
		_segment = "fan"
		_tick_started = Time.get_ticks_usec()
		return
	var entry: Dictionary = perf_replays[_replay]
	var tick_usec := Time.get_ticks_usec() - _tick_started
	var rebuilt: int = view.stats.rebuilds - _rebuilds_before
	if rebuilt > 0 and not entry.has("settlement"):
		entry.settlement = {"tick": tick, "tick_cpu_usec": tick_usec, "relocation_usec": view.stats.refresh_usec,
			"chunks_refreshed": rebuilt, "uploaded_bytes": view.stats.uploaded_bytes - _uploaded_before,
			"lane_open_same_tick": open, "note": "tick_cpu_usec spans physics, effects, relocation and the settlement checkpoint save"}
	_tick = tick
	await process_frame
	if open:
		_segment = "after"
		for i in AFTER_FRAMES:
			await process_frame
		_segment = ""
		entry.visibility_after = _visibility(view, true)
		entry.memory_after_settle = _memory()
		await _snap("after")
		entry.merge(_summarize(entry))
		_frames = []
	_tick_started = Time.get_ticks_usec()

## Mirrors main.gd apply_graphics for the renderer only. The proof's Low replay swaps the paper
## view but keeps the ledger's settings so both replays hash equal; this restores Low's MSAA and lights.
func _apply_preset_rendering(low: bool) -> void:
	root.msaa_3d = Viewport.MSAA_2X if low else Viewport.MSAA_4X
	if game.venue != null:
		(game.venue.get("accent_lights") as Node3D).visible = not low
	game.spotlight.visible = not low

func _on_post_draw() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_pointer_free = false
	var now := Time.get_ticks_usec()
	if _segment.is_empty():
		_last_usec = now
		return
	var rid := root.get_viewport_rid()
	_frames.append({"segment": _segment, "tick": _tick,
		"interval_ms": (now - _last_usec) / 1000.0 if _last_usec > 0 else -1.0,
		"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
		"render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)})
	_last_usec = now

func _summarize(entry: Dictionary) -> Dictionary:
	var by_segment := {"warmup": [], "fan": [], "after": []}
	for frame: Dictionary in _frames:
		by_segment[frame.segment].append(frame)
	var segments := {}
	for name: String in by_segment:
		segments[name] = _segment_stats(by_segment[name])
	var warm_p50: float = segments.fan.get("frame_interval_ms", {}).get("p50", 0.0)
	var threshold := maxf(STALL_FLOOR_MS, STALL_FACTOR * warm_p50)
	var stalls := []
	var window := []
	var settle_tick: int = entry.get("settlement", {}).get("tick", -1)
	var settle_frame := {}
	for index in _frames.size():
		var frame: Dictionary = _frames[index]
		if frame.segment != "warmup" and frame.interval_ms > threshold:
			stalls.append({"index": index, "segment": frame.segment, "tick": frame.tick, "interval_ms": frame.interval_ms})
		if frame.segment == "fan" and frame.tick == settle_tick and settle_frame.is_empty():
			settle_frame = frame.duplicate()
			settle_frame.index = index
	if not settle_frame.is_empty():
		var at: int = settle_frame.index
		window = _frames.slice(maxi(0, at - WINDOW_FRAMES), mini(_frames.size(), at + WINDOW_FRAMES + 1))
		# Godot resolves GPU timestamps a frame or more late; report the worst of the next three.
		var gpu_late := 0.0
		for k in range(at, mini(_frames.size(), at + 3)):
			gpu_late = maxf(gpu_late, float(_frames[k].gpu_ms))
		settle_frame.gpu_ms_worst_next_3 = gpu_late
	return {"segments": segments, "settlement_frame": settle_frame, "frames_around_settlement": window,
		"cold_stalls": {"threshold_ms": threshold, "rule": "interval > max(33.3 ms, 3 x fan-segment p50), warmup excluded",
			"count": stalls.size(), "frames": stalls}}

func _segment_stats(frames: Array) -> Dictionary:
	if frames.is_empty():
		return {"frames": 0}
	var keys := ["interval_ms", "gpu_ms", "render_cpu_ms", "draw_calls", "primitives", "objects"]
	var result := {"frames": frames.size()}
	for key: String in keys:
		var values := []
		for frame: Dictionary in frames:
			if key != "interval_ms" or frame[key] >= 0.0:
				values.append(float(frame[key]))
		result["frame_interval_ms" if key == "interval_ms" else key] = _stats(values)
	return result

func _stats(values: Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for value: float in sorted:
		total += value
	var pick := func(q: float) -> float: return sorted[clampi(ceili(q * sorted.size()) - 1, 0, sorted.size() - 1)]
	return {"n": sorted.size(), "mean": total / sorted.size(), "p50": pick.call(0.5), "p95": pick.call(0.95),
		"p99": pick.call(0.99), "worst": sorted[-1]}

func _memory() -> Dictionary:
	return {"static_bytes": OS.get_static_memory_usage(), "static_peak_bytes": OS.get_static_memory_peak_usage(),
		"video_mem_used_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"buffer_mem_used_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
		"texture_mem_used_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"pile_instance_buffer_bytes": game.packed_view.gpu_instance_bytes()}

## ALL_LIVE visibility: uploads cover every live ID, and natively the renderer holds those records.
## The dummy rasterizer keeps no multimesh buffers, so rehearsal reports readback as unavailable.
func _visibility(view: View, settled: bool) -> Dictionary:
	var pile: Pile = game.ledger.packed
	var uploaded := 0
	for chunk in view.chunk_count():
		uploaded += view.uploaded_count(chunk)
	var result := {"layout": "ALL_LIVE" if view.layout == View.Layout.ALL_LIVE else "other", "live": pile.live_count,
		"uploaded": uploaded, "instanced": view.instanced_count()}
	var label := "after settlement" if settled else "before the fan"
	_native_check(view.layout == View.Layout.ALL_LIVE and uploaded == pile.live_count and view.instanced_count() == pile.live_count,
		"%s: ALL_LIVE uploads every live ID (%d)" % [label, pile.live_count])
	if not native:
		result.renderer_readback = "unavailable: headless dummy rasterizer"
		return result
	var visible := 0
	var mismatched := 0
	var exact_ids := 0
	var chunks := {}
	if settled and pile is Chokepoint:
		for cell in (pile as Chokepoint).settlement_cells:
			chunks[view.chunk_of_cell(cell)] = true
	var multimeshes: Array[RID] = view._multimeshes
	for chunk in multimeshes.size():
		var count := view.uploaded_count(chunk)
		var multimesh := multimeshes[chunk]
		var held_count := RenderingServer.multimesh_get_visible_instances(multimesh)
		# The default draws every allocated instance, including none in an empty chunk.
		if held_count == -1:
			held_count = RenderingServer.multimesh_get_instance_count(multimesh)
		visible += held_count
		if held_count != count:
			mismatched += 1
			continue
		if count == 0 or (settled and not chunks.has(chunk)):
			continue
		var held := RenderingServer.multimesh_get_buffer(multimesh).slice(0, count * View.STRIDE)
		View.decode_upload_records(held)
		for slot in count:
			var sent := view.uploaded_record(chunk, slot)
			var at := slot * View.STRIDE
			var same := true
			for k in 12:
				same = same and held[at + k] == sent[k]
			same = same and held[at + 13] == sent[13] and held[at + 15] == sent[15] and absf(held[at + 14] - sent[14]) <= 0.002
			if same and held[at + 12] == sent[12]:
				exact_ids += 1
			else:
				mismatched += 1
	result.renderer_readback = {"visible_instances": visible, "mismatched": mismatched, "exact_ids_checked": exact_ids,
		"chunks_read": "all" if not settled else chunks.keys()}
	_native_check(visible == pile.live_count and mismatched == 0 and exact_ids > 0,
		"%s: renderer holds %d visible instances with exact IDs and records" % [label, pile.live_count])
	return result

func _snap(stage: String) -> void:
	if not native or _replay < 0 or not perf_replays[_replay].measured:
		return
	var snaps: Dictionary = perf_replays[_replay].get("snaps", {})
	var capture_camera := Camera3D.new()
	capture_camera.fov = game.camera.fov
	game.add_child(capture_camera)
	capture_camera.current = true
	for view_name: String in ["player", "overview"]:
		var eye := PLAYER_EYE if view_name == "player" else OVERVIEW_EYE
		capture_camera.look_at_from_position(eye, OVERVIEW_TARGET)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var file := out_dir.path_join("%s-%s-%s.png" % [stage, view_name, preset])
		var saved := image != null and image.save_png(file) == OK
		var digest := FileAccess.get_sha256(file) if saved else ""
		var before: Dictionary = snaps.get("before-%s" % view_name, {})
		var changed := stage == "before" or digest != str(before.get("sha256", digest))
		snaps["%s-%s" % [stage, view_name]] = {"path": file if saved else "",
			"size": image.get_size() if image else Vector2i.ZERO, "sha256": digest,
			"eye": [eye.x, eye.y, eye.z], "target": [OVERVIEW_TARGET.x, OVERVIEW_TARGET.y, OVERVIEW_TARGET.z]}
		_native_check(saved and not digest.is_empty() and changed
			and (render == Vector2i.ZERO or image.get_size() == render),
			"%s %s snap saved with distinct before and after frames" % [stage, view_name])
	game.camera.current = true
	capture_camera.queue_free()
	perf_replays[_replay].snaps = snaps

func finish() -> void:
	if _frame_signal().is_connected(_on_post_draw):
		_frame_signal().disconnect(_on_post_draw)
	if native and not out_dir.is_empty():
		FileAccess.open(out_dir.path_join("window-closing"), FileAccess.WRITE).store_string("closing")
	_native_check(_pointer_free and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "pointer never captured")
	var measured := perf_replays.filter(func(r: Dictionary) -> bool: return r.measured)
	_native_check(perf_replays.size() == 2 and measured.size() == 1 and measured[0].has("settlement")
		and int(measured[0].settlement.chunks_refreshed) == 4 and not measured[0].get("settlement_frame", {}).is_empty(),
		"measured %s replay drew its four-chunk settlement frame" % preset)
	var proof_checks := t.passes + t.failures
	var native_failures := native_checks.filter(func(c: Dictionary) -> bool: return not c.pass).size()
	var gameplay_ok := t.failures == 0 and proof_checks == EXPECTED_PROOF_CHECKS
	report.gameplay = {"source": "res://verify/focused/packed_chokepoint.gd", "proof_checks": proof_checks,
		"expected_checks": EXPECTED_PROOF_CHECKS, "proof_failures": t.failures, "status": "pass" if gameplay_ok else "fail",
		"seed": SEED, "fixed_dt": DT, "replays": replays}
	report.native_checks = {"count": native_checks.size(), "failures": native_failures, "items": native_checks}
	report.performance = {"gated": false,
		"gpu_timing": "Godot viewport GPU time from timestamp queries" if native else "unavailable: headless dummy rasterizer",
		"frame_interval": "CPU wall clock between %s signals; one fixed fan tick per frame" % ("frame_post_draw" if native else "process_frame (headless, nothing drawn)"),
		"replays": perf_replays}
	report.ids = {}
	if replays.size() == 2:
		report.ids = {"settled_sha256": replays[0].settled_sha256, "paid_sha256": replays[0].paid_sha256}
	report.status = "pass" if gameplay_ok and native_failures == 0 else "fail"
	var file := FileAccess.open(out_dir.path_join("result.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	print("FOCUSED packed-chokepoint-native %s: %d proof checks (%d failures), %d native checks (%d failures)" % [
		report.status.to_upper(), proof_checks, t.failures, native_checks.size(), native_failures])
	quit(0 if report.status == "pass" else 1)
