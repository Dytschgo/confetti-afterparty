extends SceneTree
## Opt-in native renderer check for the packed pile prototype. It draws in a real window, so it
## is not part of the silent suite. Launch it through scripts/verify-packed-pile-native.ps1, which
## opens a no-focus window with Dummy audio and watches the Win32 foreground from outside.
##
## godot --audio-driver Dummy --path . --resolution 1920x1080 --script res://verify/focused/packed_pile_native.gd
##   -- --out=<dir> --count=100000 --seed=4819 [--low]
##
## Uses the prototype scene in the real Venue room, ALL_LIVE, the root viewport and the scripted strip
## cut from packed_pile_route.gd. It never captures the pointer and never reads OS input.

const Pile = preload("res://game/buried/packed_pile.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")
const Route = preload("res://verify/focused/packed_pile_route.gd")
const Bench = preload("res://verify/focused/packed_pile_bench.gd")
const Venue = preload("res://game/venue.gd")
const PROTOTYPE = preload("res://game/buried/packed_pile_prototype.tscn")

const WARMUP_FRAMES := 240
const IDLE_FRAMES := 600
const CLOSEUP_FRAMES := 300
const MOTION_FRAMES := 600
const AFTER_FRAMES := 300
const MAX_CUT_FRAMES := 4000
const HALF_MAX := 65504.0

var out_dir := ""
var count := 100000
var seed_value := 4819
var low := false
var render := Vector2i.ZERO

var proto: Node3D
var pile: Pile
var view: PileView
var failures := 0
var checks := 0
var log_lines := PackedStringArray()
var report := {}

var _segment := ""
var _last_usec := 0
var _samples := {}
var _pointer_ok := true

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out_dir = argument.trim_prefix("--out=")
		elif argument.begins_with("--count="):
			count = int(argument.trim_prefix("--count="))
		elif argument.begins_with("--seed="):
			seed_value = int(argument.trim_prefix("--seed="))
		elif argument == "--low":
			low = true
		elif argument.begins_with("--render="):
			var parts := argument.trim_prefix("--render=").split("x")
			render = Vector2i(int(parts[0]), int(parts[1]))
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("user://packed-pile-native")
	DirAccess.make_dir_recursive_absolute(out_dir)
	call_deferred("_run")

func _check(condition: bool, label: String) -> bool:
	checks += 1
	if condition:
		_say("PASS: " + label)
	else:
		failures += 1
		_say("FAIL: " + label)
	return condition

func _say(line: String) -> void:
	print(line)
	log_lines.append(line)

func _run() -> void:
	var started := Time.get_ticks_msec()
	var viewport_rid := root.get_viewport_rid()
	# Window isolation first, before anything heavy is built.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	# Display scaling can enlarge the requested window. Pin the drawn size to the requested one.
	if render != Vector2i.ZERO and DisplayServer.window_get_size() != render:
		DisplayServer.window_set_size(render)
	for i in 5:
		await process_frame
	var screen := DisplayServer.window_get_current_screen()
	report.window = {"screen": screen, "screen_scale": DisplayServer.screen_get_scale(screen), "screen_dpi": DisplayServer.screen_get_dpi(screen),
		"screen_size": DisplayServer.screen_get_size(screen), "position": DisplayServer.window_get_position(),
		"window_size": DisplayServer.window_get_size(), "texture_size": root.get_texture().get_size(), "root_size": root.size,
		"content_scale_factor": root.content_scale_factor, "content_scale_size": root.content_scale_size}
	_say("window: %s" % report.window)
	_check(render == Vector2i.ZERO or (root.size == render and DisplayServer.window_get_size() == render),
		"window and root viewport are %s (got %s, %s)" % [render, DisplayServer.window_get_size(), root.size])
	# Tells the outside runner the passthrough window is up, for its hit test.
	FileAccess.open(out_dir.path_join("window-ready"), FileAccess.WRITE).store_string(str(OS.get_process_id()))
	_check(DisplayServer.get_name() == "Windows", "native Windows display server (%s)" % DisplayServer.get_name())
	_check(AudioServer.get_driver_name() == "Dummy", "Dummy audio driver")
	_check(DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS), "window started with no_focus")
	_check(DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH), "window is mouse passthrough")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "pointer is free at start")
	_check(DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED, "vsync disabled for uncapped frame intervals")
	var memory_before := OS.get_static_memory_usage()

	proto = PROTOTYPE.instantiate()
	proto.piece_count = count
	proto.seed_value = seed_value
	proto.low = low
	proto.shell_layout = false
	view = proto.view
	# Keep the uploaded buffers for the ID audit against Compatibility renderer readback.
	view.keep_uploads = true
	var build_started := Time.get_ticks_usec()
	root.add_child(proto)
	var build_ms := (Time.get_ticks_usec() - build_started) / 1000.0
	proto.set_process_unhandled_input(false)
	proto.set_physics_process(false)
	pile = proto.pile
	var venue: Node3D = null
	for child in proto.get_children():
		if child.get_script() == Venue:
			venue = child
	# Mirror main.gd apply_graphics: Normal uses MSAA 2x and the accent lights, Low neither.
	var texture_size_before_msaa := root.get_texture().get_size()
	root.msaa_3d = Viewport.MSAA_2X if low else Viewport.MSAA_4X
	if venue != null:
		venue.accent_lights.visible = not low
	_check(venue != null, "prototype built the real Venue dance floor")
	_check(view.layout == PileView.Layout.ALL_LIVE and view.low == low, "view is ALL_LIVE with the requested preset")
	_check(pile.initial_count == count and pile.seed_value == seed_value, "pile recipe %d pieces, seed %d" % [count, seed_value])

	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	RenderingServer.frame_post_draw.connect(_on_post_draw)

	var settings := {
		"preset": "Low" if low else "Normal", "count": count, "seed": seed_value, "layout": "ALL_LIVE",
		"window_size": DisplayServer.window_get_size(), "root_size": root.size, "viewport_texture_size_reported": root.get_texture().get_size(),
		"viewport_texture_size_before_msaa": texture_size_before_msaa, "stretch_base_size": root.get_visible_rect().size,
		"msaa_3d": root.msaa_3d, "accent_lights": venue != null and venue.accent_lights.visible,
		"piece_mesh_triangles": view.mesh_triangles(), "piece_mesh_vertices": view.mesh_vertices(),
		"pile_casts_shadows": not low, "shadowed_lights_in_scene": _shadowed_lights(proto),
		"vsync": "disabled", "max_fps": Engine.max_fps, "camera_fov_v": proto.camera.fov,
		"renderer_method": RenderingServer.get_current_rendering_method(),
		"renderer_driver": RenderingServer.get_current_rendering_driver_name(),
	}
	var hardware := {
		"adapter": RenderingServer.get_video_adapter_name(), "vendor": RenderingServer.get_video_adapter_vendor(),
		"api": RenderingServer.get_video_adapter_api_version(), "adapter_type": RenderingServer.get_video_adapter_type(),
		"processor": OS.get_processor_name(), "cores": OS.get_processor_count(), "engine": Engine.get_version_info().string,
		"screen_size": DisplayServer.screen_get_size(), "screen_refresh_hz": DisplayServer.screen_get_refresh_rate(),
	}
	report.merge({"settings": settings, "hardware": hardware, "build_ms": build_ms,
		"gpu_timing": "pending", "segments": {}, "captures": {}, "audits": {}, "memory": {}})

	# Initial audit: what the renderer holds is exactly the live set.
	report.audits.initial = _audit("initial")
	report.memory.after_build = _memory(memory_before)

	# Warmup: every pose once, discarded from the measured samples but reported.
	var poses: Dictionary = Bench.CAMERAS
	_begin("warmup")
	for i in WARMUP_FRAMES:
		var name: String = ["doorway", "closeup", "cut"][(i * 3) / WARMUP_FRAMES]
		_pose(poses[name])
		await process_frame
	_end()

	_pose(poses.doorway)
	report.captures["doorway-before"] = await _capture("doorway-before")
	_pose(poses.closeup)
	report.captures["closeup"] = await _capture("closeup")

	_pose(poses.doorway)
	await _settle()
	_begin("idle-doorway")
	for i in IDLE_FRAMES:
		await process_frame
	_end()

	_pose(poses.closeup)
	await _settle()
	_begin("idle-closeup")
	for i in CLOSEUP_FRAMES:
		await process_frame
	_end()

	# Camera motion: a deterministic walk across the entry corridor with a yaw and pitch sweep,
	# advanced by frame index so Normal and Low see the same poses.
	_pose(poses.doorway)
	await _settle()
	_begin("camera-motion")
	for i in MOTION_FRAMES:
		var t := float(i) / MOTION_FRAMES
		var x := -3.0 + 6.0 * (0.5 - 0.5 * cos(t * TAU))
		var z := 7.9 - 1.3 * sin(t * PI)
		proto.set_pose(Vector2(x, z), 0.65 * sin(t * TAU * 2.0), -0.08 - 0.12 * sin(t * TAU))
		await process_frame
	_end()

	# Repeated cutting: one six-ID pulse of the scripted strip route every frame. That is a stress
	# rate, about 11x the game's one pulse per 0.19 s at 60 fps. The camera stands where the route stands.
	_pose(poses.cut)
	await _settle()
	var taken := PackedInt32Array()
	var pulses := 0
	var stalls := 0
	var cleared := false
	var pulse_usec := PackedInt64Array()
	var chunks_rebuilt := PackedInt32Array()
	var uploaded := PackedInt64Array()
	var live_before := pile.live_count
	_begin("cutting")
	for i in MAX_CUT_FRAMES:
		var front := Route._front_row(pile)
		if front < 0:
			cleared = true
			break
		var face_z := Pile.ROOM_ORIGIN.z + (front + 1) * Pile.CELL_SIZE
		proto.set_pose(Vector2(0.0, minf(6.4, face_z + 0.7)), 0.0, -0.18)
		var pulse_started := Time.get_ticks_usec()
		var step := Route.cut_strip(pile, view, 6, 1)
		pulse_usec.append(Time.get_ticks_usec() - pulse_started)
		pulses += int(step.pulses)
		var step_rebuilt: PackedInt32Array = step.chunks_rebuilt
		var step_uploaded: PackedInt64Array = step.uploaded_bytes
		if not step_rebuilt.is_empty():
			chunks_rebuilt.append(step_rebuilt[0])
			uploaded.append(step_uploaded[0])
		var ids: PackedInt32Array = step.ids
		taken.append_array(ids)
		stalls = stalls + 1 if ids.is_empty() else 0
		if stalls >= 8:
			break
		await process_frame
	_end()
	var unique := {}
	var stale_live := 0
	for id in taken:
		unique[id] = true
		if pile.is_live(id):
			stale_live += 1
	var cut := {"cleared": cleared, "pulses": pulses, "taken": taken.size(), "taken_unique": unique.size(),
		"live_before": live_before, "live_after": pile.live_count, "stalled": stalls >= 8,
		"pulse_cpu_usec": _stats(Array(pulse_usec)), "chunks_rebuilt": _stats(Array(chunks_rebuilt)),
		"uploaded_bytes": _stats(Array(uploaded)),
		"standing_clear_at_end": pile.can_stand_at(Vector2(0.0, 3.0), Route.RADIUS)}
	report.cut = cut
	_check(cleared, "strip cut to bare floor in %d pulses" % pulses)
	_check(taken.size() == unique.size(), "no ID taken twice (%d)" % taken.size())
	_check(stale_live == 0, "every taken ID is spent")
	_check(live_before - pile.live_count == unique.size() and pile.initial_count - pile.live_count == unique.size(),
		"cut conservation: initial %d = live %d + taken %d" % [pile.initial_count, pile.live_count, unique.size()])
	_check(cut.standing_clear_at_end, "player can stand inside the cut")
	report.audits.after_cut = _audit("after-cut", unique)

	_pose(poses.doorway)
	report.captures["doorway-after"] = await _capture("doorway-after")
	_pose(poses.cut)
	report.captures["inside-cut"] = await _capture("inside-cut")
	_pose(poses.doorway)
	await _settle()
	_begin("idle-doorway-after-cut")
	for i in AFTER_FRAMES:
		await process_frame
	_end()
	_check(_pointer_ok and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "pointer never captured")
	report.memory.end = _memory(memory_before)

	FileAccess.open(out_dir.path_join("window-closing"), FileAccess.WRITE).store_string("closing")
	RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	for name: String in _samples:
		report.segments[name] = _segment_report(_samples[name])
	var gpu_total := 0.0
	for name: String in report.segments:
		gpu_total += float(report.segments[name].gpu_ms.get("worst", 0.0))
	report.gpu_timing = "measured: Godot viewport GPU render time from GL timestamp queries" if gpu_total > 0.0 \
		else "unsupported: GPU time read zero; frame intervals are CPU wall-clock frame intervals"

	# The other preset built over the same pile state in a separate, unrendered scenario.
	report.audits.other_preset_after_cut = _other_preset_audit(unique)
	report.ids = {"initial_sha256": report.audits.initial.live_sha256, "after_cut_sha256": report.audits.after_cut.live_sha256,
		"taken_sha256": _sha(_sorted_keys(unique))}
	report.checks = checks
	report.failures = failures
	report.status = "pass" if failures == 0 else "fail"
	report.runtime_s = (Time.get_ticks_msec() - started) / 1000.0
	var file := FileAccess.open(out_dir.path_join("result.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	_say("packed pile native %s: %d checks, %d failures" % [report.status, checks, failures])
	quit(0 if failures == 0 else 1)

func _pose(pose: Array) -> void:
	var at: Vector3 = pose[0]
	proto.set_pose(Vector2(at.x, at.z), pose[1], pose[2])

func _settle() -> void:
	for i in 20:
		await process_frame

func _capture(name: String) -> Dictionary:
	await _settle()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := out_dir.path_join("%s-%s.png" % [name, "low" if low else "normal"])
	image.save_png(path)
	_check(render == Vector2i.ZERO or image.get_size() == render, "%s capture is %s" % [name, image.get_size()])
	return {"path": path, "size": image.get_size(), "camera": [proto.camera.global_position, proto.camera.rotation]}

func _begin(name: String) -> void:
	_samples[name] = {"interval_usec": [], "gpu_ms": [], "cpu_ms": [], "draw_calls": [], "primitives": [], "objects": []}
	_last_usec = 0
	_segment = name

func _end() -> void:
	_segment = ""

func _on_post_draw() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_pointer_ok = false
	var now := Time.get_ticks_usec()
	if _segment.is_empty():
		_last_usec = now
		return
	var sample: Dictionary = _samples[_segment]
	if _last_usec > 0:
		sample.interval_usec.append(now - _last_usec)
	_last_usec = now
	var viewport_rid := root.get_viewport_rid()
	sample.gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid))
	sample.cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid))
	sample.draw_calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	sample.primitives.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	sample.objects.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))

func _segment_report(sample: Dictionary) -> Dictionary:
	var intervals_ms: Array = sample.interval_usec.map(func(v: int) -> float: return v / 1000.0)
	return {"frames": intervals_ms.size(), "frame_interval_ms": _stats(intervals_ms), "gpu_ms": _stats(sample.gpu_ms),
		"render_cpu_ms": _stats(sample.cpu_ms), "draw_calls": _stats(sample.draw_calls),
		"primitives": _stats(sample.primitives), "objects": _stats(sample.objects)}

func _stats(values: Array) -> Dictionary:
	if values.is_empty():
		return {}
	var total := 0.0
	for value in values:
		total += float(value)
	return {"n": values.size(), "mean": total / values.size(), "p50": Route.percentile(values, 0.5),
		"p95": Route.percentile(values, 0.95), "p99": Route.percentile(values, 0.99), "worst": Route.percentile(values, 1.0)}

func _memory(baseline: int) -> Dictionary:
	return {"static_bytes": OS.get_static_memory_usage(), "static_peak_bytes": OS.get_static_memory_peak_usage(),
		"static_delta_from_start_bytes": OS.get_static_memory_usage() - baseline,
		"video_mem_used_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"buffer_mem_used_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
		"texture_mem_used_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"pile_instance_buffer_bytes": view.gpu_instance_bytes(), "pile_pose_cache_bytes": view.pose_cache_bytes(),
		"kept_upload_references_note": "keep_uploads holds references to the buffers already passed to the renderer"}

func _live_ids() -> PackedInt32Array:
	var ids := PackedInt32Array()
	for id in pile.initial_count:
		if pile.is_live(id):
			ids.append(id)
	return ids

## The uploaded set equals the live set, and the renderer holds exactly those records: per chunk
## the same visible count, exact IDs, transforms, shape, color and cover. Fold can round to binary16.
func _audit(label: String, taken := {}) -> Dictionary:
	var live := _live_ids()
	var uploaded := view.uploaded_ids()
	uploaded.sort()
	var renderer_mismatch := 0
	var exact_ids := 0
	var multimeshes: Array[RID] = view._multimeshes
	for chunk in multimeshes.size():
		var visible := view.uploaded_count(chunk)
		if visible == 0:
			continue
		var rid := multimeshes[chunk]
		if RenderingServer.multimesh_get_visible_instances(rid) != visible:
			renderer_mismatch += 1
			continue
		var held := RenderingServer.multimesh_get_buffer(rid).slice(0, visible * PileView.STRIDE)
		PileView.decode_upload_records(held)
		for slot in visible:
			var sent := view.uploaded_record(chunk, slot)
			var at := slot * PileView.STRIDE
			for k in 12:
				if held[at + k] != sent[k]:
					renderer_mismatch += 1
			if held[at + 13] != sent[13] or held[at + 15] != sent[15] or absf(held[at + 14] - sent[14]) > 0.002:
				renderer_mismatch += 1
			if held[at + 12] == sent[12]:
				exact_ids += 1
			else:
				renderer_mismatch += 1
	var overlap := 0
	for id in uploaded:
		if taken.has(id):
			overlap += 1
	var result := {"live": live.size(), "uploaded": uploaded.size(), "live_sha256": _sha(live), "uploaded_sha256": _sha(uploaded),
		"renderer_record_mismatches": renderer_mismatch, "gpu_custom_id_exact": exact_ids,
		"uploaded_taken_overlap": overlap}
	_check(uploaded == live, "%s: uploaded ID set equals the %d live IDs" % [label, live.size()])
	_check(renderer_mismatch == 0, "%s: renderer holds the uploaded records (count, ID, transform, shape, cover)" % label)
	_check(overlap == 0, "%s: no taken ID is drawn" % label)
	return result

func _other_preset_audit(taken: Dictionary) -> Dictionary:
	var scenario := RenderingServer.scenario_create()
	var other := PileView.new()
	other.keep_uploads = true
	other.setup(pile, scenario, PileView.Layout.ALL_LIVE, not low)
	var ids := other.uploaded_ids()
	ids.sort()
	var live := _live_ids()
	var overlap := 0
	for id in ids:
		if taken.has(id):
			overlap += 1
	_check(ids == live and overlap == 0, "%s preset over the same cut pile uploads exactly the live IDs" % ("Normal" if low else "Low"))
	var result := {"preset": "Normal" if low else "Low", "uploaded": ids.size(), "uploaded_sha256": _sha(ids)}
	other.free()
	RenderingServer.free_rid(scenario)
	return result

func _shadowed_lights(node: Node) -> int:
	var total := int(node is Light3D and (node as Light3D).shadow_enabled and (node as Light3D).is_visible_in_tree())
	for child in node.get_children():
		total += _shadowed_lights(child)
	return total

static func _sorted_keys(values: Dictionary) -> PackedInt32Array:
	var ids := PackedInt32Array(values.keys())
	ids.sort()
	return ids

static func _sha(ids: PackedInt32Array) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(ids.to_byte_array())
	return context.finish().hex_encode()
