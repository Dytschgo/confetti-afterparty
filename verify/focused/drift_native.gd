extends "res://verify/focused/drift.gd"
## Replay the offline audit route in a real Venue without creating the interactive pilot,
## which captures the mouse. Only scripts/verify-drift-native.ps1 opts into a window.
const Venue = preload("res://game/venue.gd")
var model := Drift.new()
var display := View.new()
var camera := Camera3D.new()
var native := false
var low := false
var resolution := Vector2i.ZERO
var last_frame_usec := 0
var report := {"stages": {}, "frames": [], "captures": [], "mode": "rehearsal"}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	native = args.has("--native-window")
	low = args.has("--low")
	resolution = Vector2i(1280, 720) if low else Vector2i(1920, 1080)
	for arg in args:
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
		if arg.begins_with("--seed="):
			report.seed = int(arg.trim_prefix("--seed="))
	var valid := DisplayServer.get_name() == "headless" and args.has("--rehearsal")
	if native:
		valid = DisplayServer.get_name() == "Windows" and not args.has("--rehearsal") and ProjectSettings.get_setting("display/window/size/no_focus", false)
	if not valid or AudioServer.get_driver_name() != "Dummy" or not report.has("seed") or not DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder.path_join("result.json")):
		printerr("Drift measurement requires the matching display, Dummy audio, seed and fresh output folder")
		quit(2)
		return
	if native:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		report.mode = "native"
	report.preset = "low" if low else "normal"
	report.edge = args.has("--dense-edge")
	_run.call_deferred()

func _run() -> void:
	if native:
		await process_frame
		if not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS) or not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH):
			quit(2)
			return
		FileAccess.open(folder.path_join("window-ready"), FileAccess.WRITE).store_string(str(OS.get_process_id()))
		check(root.size == resolution and DisplayServer.window_get_size() == resolution, "viewport resolution")
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		report.gpu = RenderingServer.get_video_adapter_name()
		report.renderer = RenderingServer.get_current_rendering_method()
		report.resolution = [resolution.x, resolution.y]
	root.msaa_3d = Viewport.MSAA_2X if low else Viewport.MSAA_4X
	var room := Venue.new()
	root.add_child(room)
	room.build(1)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-1.1, -0.6, 0)
	root.add_child(light)
	root.add_child(camera)
	camera.fov = 77
	camera.current = true
	var start := Time.get_ticks_usec()
	var ok := model.setup(report.seed, Drift.EDGE_PITCH) if report.edge else model.setup(report.seed)
	if not ok:
		quit(1)
		return
	report.build_usec = Time.get_ticks_usec() - start
	report.initial = model.initial_count
	report.pitch_m = [model.pitch.x, model.pitch.y]
	start = Time.get_ticks_usec()
	display.setup(model, camera.get_world_3d().scenario, low)
	report.view_setup_usec = Time.get_ticks_usec() - start
	_pose("doorway")
	if native:
		for i in 60:
			await RenderingServer.frame_post_draw
	await _stage("before", -1)
	var z := 5.0
	var partial := false
	var last_tick := -1
	for tick in 500:
		last_tick = tick
		var eye := Vector3(0, 1.64, z)
		var dir := Vector3(0.14 * sin(tick*0.25), -1.64, -0.62)
		camera.position = eye
		camera.look_at(eye + dir)
		var t := Time.get_ticks_usec()
		var ids := model.pull(eye, dir)
		display.apply_pull(ids)
		var pull_usec := Time.get_ticks_usec() - t
		removed.append_array(ids)
		# Three render steps per 20 Hz pull. Headless advances the same poses without drawing.
		for step in 3:
			t = Time.get_ticks_usec()
			display.animate(1.0/60.0, eye + Vector3(0.3,-0.6,-0.9))
			var animate_usec := Time.get_ticks_usec() - t
			check(display.count == model.live_count + display.flying, "in-flight ownership")
			if native:
				await RenderingServer.frame_post_draw
				var end := Time.get_ticks_usec()
				var rid := root.get_viewport_rid()
				report.frames.append({"tick": tick, "step": step, "end_usec": end,
					"interval_ms": (end - last_frame_usec) / 1000.0 if last_frame_usec else null,
					"pull_usec": pull_usec if step == 0 else 0, "animate_usec": animate_usec,
					"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
					"render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid),
					"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					"flying": display.flying})
				last_frame_usec = end
			else:
				await process_frame
			check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "free pointer")
		if model.can_walk_axis(Vector2(0,z), Vector2(0,z-0.045),0.28):
			z -= 0.045
		if z < 2.65 and not partial:
			await _stage("partial", tick)
			partial = true
		if z < -0.25:
			break
	check(partial and z < -0.25 and model.can_walk_axis(Vector2(0,5), Vector2(0,-1), 0.28), "complete walkable cut")
	await _stage("after", last_tick)
	if native:
		FileAccess.open(folder.path_join("window-closing"), FileAccess.WRITE).store_string("done")
		check(report.frames.any(func(f): return f.gpu_ms > 0), "GPU timestamps")
		check(report.stages.before.front_sha256 != report.stages.after.front_sha256, "front image changed")
		report.timings = {}
		for field in ["interval_ms", "gpu_ms", "render_cpu_ms", "pull_usec", "animate_usec"]:
			var values := PackedFloat64Array()
			for frame: Dictionary in report.frames:
				if frame[field] != null and (field != "pull_usec" or frame.step == 0):
					values.append(frame[field])
			values.sort()
			if not values.is_empty():
				report.timings[field] = {"samples": values.size(), "p95": values[ceili(values.size()*0.95)-1],
					"p99": values[ceili(values.size()*0.99)-1], "max": values[-1]}
	report.checks = checks
	report.failures = failures
	report.status = "pass" if failures.is_empty() else "fail"
	display.release()
	FileAccess.open(folder.path_join("result.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("DRIFT MEASURE ", report.status, " ", checks, " checks, ", removed.size(), " removed")
	quit(0 if failures.is_empty() else 1)

func _pose(key: String) -> void:
	var pose: Array = CAMERAS[key]
	camera.position = pose[0]
	camera.rotation = Vector3(pose[2], pose[1], 0)

func _digest(data: PackedByteArray) -> String:
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	if not data.is_empty():
		hash_context.update(data)
	return hash_context.finish().hex_encode()

func _stage(stage: String, tick: int) -> void:
	display.animate(1, Vector3.ZERO)
	check(conserved(model, removed) and supported(model), stage + " ownership and support")
	var ids := display.visible_ids()
	var expected := PackedInt32Array()
	for cell in model.cell_count():
		for layer in model.depth(cell):
			expected.append(model.piece(cell, layer))
	expected.sort()
	var sorted := ids.duplicate()
	sorted.sort()
	check(sorted == expected and display.flying == 0, stage + " displayed live IDs")
	report.stages[stage] = {"tick": tick, "live": model.live_count, "removed": removed.size(),
		"slides": model.slides, "live_sha256": _digest(sorted.to_byte_array()),
		"taken_sha256": _digest(removed.to_byte_array()), "heights_sha256": _digest(model.live_depths()),
		"placements_sha256": _digest(model.placements().to_byte_array())}
	if not native:
		return
	last_frame_usec = 0
	for key in CAMERAS:
		if low and key not in ["doorway", "front"]:
			continue
		_pose(key)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var file := "drift-%s-%s-%s.png" % [stage, key, report.preset]
		check(image.get_size() == resolution and image.save_png(folder.path_join(file)) == OK, file)
		if key == "front":
			report.stages[stage].front_sha256 = FileAccess.get_sha256(folder.path_join(file))
		report.captures.append(file)
	var raw := RenderingServer.multimesh_get_buffer(display._multimesh).slice(0, ids.size()*Paper.STRIDE)
	Paper.decode_upload_records(raw)
	var matches := raw.size() == ids.size()*Paper.STRIDE
	if matches:
		for i in ids.size():
			if raw[i*Paper.STRIDE + Paper.CUSTOM_X] != ids[i]:
				matches = false
				break
	check(matches and RenderingServer.multimesh_get_visible_instances(display._multimesh) == ids.size(), stage + " renderer IDs")
