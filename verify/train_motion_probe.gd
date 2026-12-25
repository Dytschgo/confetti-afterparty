extends Node
## Private Windows export probe. Keep fixed-input comparisons in tour_sweep_probe.
const Game = preload("res://game/scale/grand_tour.gd")
const PITCH := 10.3
const SPEED := 3.7
const TOTAL := 100_000_000
const SAMPLE_US := 9_300_000
const PAIRED_FRAMES := 558
const CROSSING := 114
const HZ := 60.0
const MAX_FRAMES_PER_POSE := 20000
var game: Game
var out: String
var trace := []
var report := {}
var picked := 0
var inject := false
var paired := false
var timed_model
var timed_view

# Only on request, use the same timing subclasses as the CPU fixture.
# Keep the packaged game scripts and default timing path unchanged.
func _profile_setup() -> bool:
	var profile = load("res://verify/focused/pulse_profile.gd")
	if not profile:
		return false
	timed_model = profile.TimedField.new()
	if not timed_model.setup(TOTAL,game.tour.seed_value(),{},true,game.tower_layout):
		return false
	if timed_model.remaining != game.field.remaining or timed_model.first != game.field.first:
		return false
	game.view.release()
	game.field = timed_model
	timed_view = profile.TimedView.new()
	game.view = timed_view
	report["load"]["replacement_start"] = Time.get_ticks_usec()
	timed_view.setup(timed_model,game.get_world_3d().scenario,game.low)
	report["load"]["replacement_ready"] = Time.get_ticks_usec()
	for deck in game.encore.paving:
		timed_view.bind_deck(deck)
	game._refresh_kit()
	return true

var no_train := false
const EMPTY_POSES := ["standing", "walking", "sweep"]
const EMPTY_STRIDE := 7
var blank := PackedFloat64Array()

func _ready() -> void:
	if not OS.has_feature("template") or DisplayServer.get_name() != "Windows" or AudioServer.get_driver_name() != "Dummy" or not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS):
		get_tree().quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH,true)
	var keep_pacing := OS.get_cmdline_user_args().has("--game-pacing")
	if not keep_pacing:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0 if OS.get_cmdline_user_args().has("--uncapped") else 60
	report["game_pacing"] = keep_pacing
	report["vsync_mode"] = DisplayServer.window_get_vsync_mode()
	report["fps_cap"] = Engine.max_fps
	report["timing_note"] = "Wait includes physics and scheduling. Render CPU/GPU counters may lag and overlap wall-clock phases."
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	run.call_deferred()

func _save_trace() -> void:
	# Keep JSON serialization outside the samples, without creating one huge String.
	var stream := FileAccess.open(out+"/trace.json",FileAccess.WRITE)
	stream.store_string("[")
	for i in trace.size():
		stream.store_line(("" if i == 0 else ",") + JSON.stringify(trace[i]))
	stream.store_line("]")
	stream.close()

func _fail(reason: String, code := 4) -> bool:
	printerr(reason)
	_save_trace()
	get_tree().quit(code)
	return false

# Snapshot counters outside sampled frames. Video memory is renderer accounting,
# not adapter residency. Release builds may expose zero for unsupported metrics.
func _train_bytes() -> Dictionary:
	return {"static":OS.get_static_memory_usage(),"peak_static":OS.get_static_memory_peak_usage(),
		"video":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"texture":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"buffer":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)}

func run() -> void:
	report["load"] = {"probe_entry":Time.get_ticks_usec()}
	report["low"] = null
	report["route"] = "empty viewport"
	out = OS.get_cmdline_user_args()[0]
	inject = OS.get_cmdline_user_args().has("--inject-drift")
	paired = OS.get_cmdline_user_args().has("--paired-sweep")
	no_train = OS.get_cmdline_user_args().has("--no-train")
	report["no_train"] = no_train
	report["empty_viewport"] = OS.get_cmdline_user_args().has("--empty-viewport")
	if report["empty_viewport"]:
		if paired or inject or no_train:
			_fail("Empty viewport requires real-time mode alone")
			return
		await _blank_run()
		return
	if no_train and (paired or inject):
		_fail("No-train control requires unmodified real-time inputs")
		return
	var low := out.get_file().contains("low")
	get_tree().set_meta("tour_settings",{"low_graphics":low})
	report["load"]["game_start"] = Time.get_ticks_usec()
	game = Game.new()
	game.automated = true
	game.origin_path = out+"/isolated"
	get_tree().root.add_child(game)
	report["load"]["game_ready"] = Time.get_ticks_usec()
	game.set_physics_process(false)
	game.tour.stage = 8
	game.tour.rank = 5
	game.tour.skills = [2,1,2]
	game.tour.motor = 4
	game.tour.medals = 255
	game.tour.elite = [3,3,2]
	report["load"]["stage_start"] = Time.get_ticks_usec()
	game._load_stage()
	report["load"]["stage_ready"] = Time.get_ticks_usec()
	report["low"] = game.low
	report["stage"] = game.tour.stage
	report["route"] = "control/sweep" if paired else "standing/walking/sweep"
	if OS.get_cmdline_user_args().has("--pulse-detail"):
		if not paired or not _profile_setup():
			_fail("Cannot instrument paired sweep")
			return
		report["pulse_detail"] = true
	if paired and "_chunk_workers" in game.view:
		if OS.get_cmdline_user_args().has("--six-workers"):
			game.view._chunk_workers = mini(6,game.view._chunk_workers)
		report["worker_limit"] = game.view._chunk_workers
	var room := game.room
	if not game.ready_to_save or not game.playing or not room.moving or game.field.live_count != TOTAL:
		_fail("Expected fresh Midnight Express contract")
		return
	# Confirm that the actual visible floor surfaces use the observed materials.
	var decks := room.platform_decks
	var bound := []
	var train_meshes: Array[MeshInstance3D] = []
	for node in room.find_children("*","MeshInstance3D",true,false):
		var model := node as MeshInstance3D
		if model.mesh and model.is_visible_in_tree():
			if model == room.moving or room.moving.is_ancestor_of(model):
				train_meshes.append(model)
			for i in model.mesh.get_surface_count():
				var mat := model.get_active_material(i)
				if mat is ShaderMaterial and mat in decks and mat not in bound:
					bound.append(mat)
	if decks.size() != (0 if low else 2) or bound.size() != decks.size() or (low and inject):
		_fail("Unexpected number of active train decks")
		return
	if no_train:
		if train_meshes.is_empty() or not room.is_processing() or room.moving.name != &"NightTrain":
			_fail("Expected live train before applying control")
			return
		# Only the landmark uses room._process. Leave all floor materials bound
		# at phase zero, including the static carriage reflection on Normal.
		room.set_process(false)
		room._elapsed = 0.0
		room.advance_landmark(0.0)
		room.moving.process_mode = Node.PROCESS_MODE_DISABLED
		room.moving.hide()
		for model in train_meshes:
			if model.is_visible_in_tree():
				_fail("Train mesh remained visible")
				return
		report["hidden_train_meshes"] = train_meshes.size()
		report["timing_note"] = "Train hidden, landmark clock disabled, deck shader retained at phase zero."
	game.eye.position = Vector3(0,4.1,5)
	game.eye.rotation.x = -0.08
	report["drive_hz"] = HZ
	var poses := ["standing","walking","sweep"]
	if paired:
		poses = ["control","sweep"]
		report["simulation_hz"] = HZ
		report["timing_note"] = "Fixed-step movement per draw. Wall frame intervals include frame limiting. Control runs first on untouched paper."
		room.set_process(false)
	for pose in poses:
		if not await _observe(pose):
			return
		if pose == "control" and (picked or game.field.live_count != TOTAL or game.tour.removed):
			_fail("Control changed the pile")
			return
	report["load"]["samples_complete"] = Time.get_ticks_usec()
	report["load"]["samples_complete_bytes"] = _train_bytes()
	# The resident ledger represents a prefix of each column's unique ID range.
	var remaining := 0
	var field := game.field
	for i in field.CELLS:
		var count := field.remaining[i]
		if count < 0 or count > field.first[i+1]-field.first[i]:
			_fail("Invalid column ID range")
			return
		remaining += count
	if picked <= 0 or remaining != field.live_count or picked+remaining != TOTAL or picked != game.tour.removed:
		_fail("Train sweep failed conservation")
		return
	report["picked"] = picked
	report["remaining"] = remaining
	_save_trace()
	FileAccess.open(out+"/train.json",FileAccess.WRITE).store_string(JSON.stringify(report))
	get_tree().quit()

func _empty_scene() -> bool:
	var tree := get_tree()
	var entry := tree.current_scene
	return game == null and entry != null and entry.scene_file_path == "res://verify/focused/packed_chokepoint_native_entry.tscn" and entry.get_child_count()==0 and get_child_count()==0 and tree.root.get_child_count()==2 and tree.root.get_camera_3d()==null and tree.root.disable_3d

func _blank_run() -> void:
	# These labels identify the same three timed windows, not actions.
	# Keep compact raw timings until the last draw. No 20k frame cap or disk
	# writes during measurement, even when the empty window draws at high FPS.
	report["timing_note"] = "Empty viewport. Pose names label successive 9.3 s windows. No camera, room, input or gameplay."
	report["picked"] = 0
	report["remaining"] = 0
	var tree := get_tree()
	tree.root.disable_3d = true
	var viewport := tree.root.get_viewport_rid()
	for pose in EMPTY_POSES:
		for i in 30:
			await RenderingServer.frame_post_draw
			if i == 0 and not report["load"].has("first_draw"):
				report["load"]["first_draw"] = Time.get_ticks_usec()
				report["load"]["first_draw_bytes"] = _train_bytes()
				var client := DisplayServer.window_get_size()
				var root_size := get_window().size
				report["window"] = [client.x, client.y]
				report["viewport"] = [root_size.x, root_size.y]
				var backing := get_viewport().get_texture().get_size()
				report["texture_size"] = [int(backing.x), int(backing.y)]
				report["gpu"] = RenderingServer.get_video_adapter_name()
		if not _empty_scene():
			_fail("Expected only probe and empty entry scene")
			return
		var times := PackedFloat64Array()
		var start := Time.get_ticks_usec()
		var last := start
		while last-start < SAMPLE_US:
			var sim_start := Time.get_ticks_usec()
			var sim_end := Time.get_ticks_usec()
			await tree.process_frame
			var process_start := Time.get_ticks_usec()
			await RenderingServer.frame_pre_draw
			var draw_start := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if not _empty_scene():
				_fail("Empty viewport changed during measurement")
				return
			times.append((now-last)*0.001)
			blank.append(sim_start-last)
			blank.append(sim_end-sim_start)
			blank.append(process_start-sim_end)
			blank.append(draw_start-process_start)
			blank.append(now-draw_start)
			blank.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
			blank.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			last = now
		times.sort()
		report[pose] = {"frames":times.size(),"empty_checks":times.size(),"pulses":0,
			"start_us":start,"last_draw_us":last,
			"p95":times[ceili(times.size()*0.95)-1],"p99":times[ceili(times.size()*0.99)-1],"max":times[-1]}
	report["load"]["samples_complete"] = Time.get_ticks_usec()
	report["load"]["samples_complete_bytes"] = _train_bytes()
	var file := FileAccess.open(out+"/trace.json",FileAccess.WRITE)
	file.store_string("[")
	var j := 0
	for pose in EMPTY_POSES:
		for i in report[pose]["frames"]:
			var ms := (blank[j]+blank[j+1]+blank[j+2]+blank[j+3]+blank[j+4])*0.001
			file.store_line(("" if j==0 else ",")+JSON.stringify({"pose":pose,"frame":i,"ms":ms,
				"probe_ms":blank[j]*0.001,"sim_ms":blank[j+1]*0.001,"wait_process_ms":blank[j+2]*0.001,
				"update_ms":blank[j+3]*0.001,"submit_ms":blank[j+4]*0.001,
				"render_cpu_ms":blank[j+5],"gpu_ms":blank[j+6],"input_tick":-1,"taken":0,"pulse_ms":0}))
			j += EMPTY_STRIDE
	file.store_line("]")
	file.close()
	FileAccess.open(out+"/train.json",FileAccess.WRITE).store_string(JSON.stringify(report))
	get_tree().quit()

func _observe(pose: String) -> bool:
	var room := game.room
	var eye := game.eye
	var viewport := get_viewport().get_viewport_rid()
	var tree := get_tree()
	if paired:
		# Start half a tick before the target wrap on the first 1.9 s input.
		room._elapsed = PITCH/SPEED - (CROSSING+0.5)/HZ
		room.advance_landmark(0.0)
		eye.position = Vector3(0,4.1,5.5)
		eye.rotation.x = -1.25
	for i in 30:
		await RenderingServer.frame_post_draw
		if i == 0 and not report["load"].has("first_draw"):
			report["load"]["first_draw"] = Time.get_ticks_usec()
			report["load"]["first_draw_bytes"] = _train_bytes()
			var client := DisplayServer.window_get_size()
			var root_size := get_window().size
			report["window"] = [client.x, client.y]
			report["viewport"] = [root_size.x, root_size.y]
			var backing := get_viewport().get_texture().get_size()
			report["texture_size"] = [int(backing.x), int(backing.y)]
			report["gpu"] = RenderingServer.get_video_adapter_name()
	var start := Time.get_ticks_usec()
	var last := start
	var due := start
	var prev := room.moving.position.x
	var clock := room._elapsed
	var distance := 0.0
	var worst_drift := 0.0
	var wraps := []
	var times := []
	var pulses := 0
	var drive_tick := 0
	var previous := start
	while (times.size() < PAIRED_FRAMES if paired else last-start < SAMPLE_US):
		if times.size() >= MAX_FRAMES_PER_POSE:
			return _fail("Train trace exceeded its per-pose capacity")
		var sim_start := Time.get_ticks_usec()
		var sec := times.size()/HZ if paired else (last-start)*0.000001
		if paired:
			room.advance_landmark(1.0/HZ)
		eye.position.x = 3.0*sin(sec*1.1) if pose == "walking" else 0.0
		var pulse_ms := 0.0
		var take := 0
		var input_tick := -1
		var piston_ready := false
		if pose == "sweep" or pose == "control":
			eye.position = Vector3(6.5*sin(sec*0.65),4.1,5.5*cos(sec*0.65))
			eye.rotation.x = -1.25
			if pose == "sweep" and (times.size()%6 == 0 if paired else last >= due):
				input_tick = pulses*6
				pulses += 1
				due += 100000
				if timed_view:
					timed_model.select_us = 0
					timed_view.rebuild_us = 0
					timed_view.submit_us = 0
					timed_view.calls = 0
					timed_view.sent = 0
				# Dispatch once per due draw. Recharge on the same six physics
				# ticks per held input as gameplay, never the presentation clock.
				while drive_tick < input_tick:
					game._tick_drive(1.0/HZ)
					drive_tick += 1
				piston_ready = game.boost <= 0
				var t := Time.get_ticks_usec()
				take = game._sweep(true)
				pulse_ms = (Time.get_ticks_usec()-t)*0.001
				picked += take
			var dt := 1.0/HZ if paired else (last-previous)*0.000001
			game.view.animate(dt,game.flight_target())
			game._show_target(true,true)
			game._update_hud()
		var sim_end := Time.get_ticks_usec()
		# Bracket engine phases without replacing the train's own elapsed clock.
		# The gap to process_frame can include physics, present and scheduler delays.
		await tree.process_frame
		var process_start := Time.get_ticks_usec()
		await RenderingServer.frame_pre_draw
		var draw_start := Time.get_ticks_usec()
		if inject:
			room.platform_decks[0].set_shader_parameter("carriage_x",room.moving.position.x+0.25)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var x := room.moving.position.x
		var step := prev-x
		var ms := (now-last)*0.001
		var wrap := step < -PITCH/2.0
		if wrap:
			step += PITCH
			wraps.append(ms)
		var drift := 0.0
		for mat in room.platform_decks:
			drift = maxf(drift,absf(x-mat.get_shader_parameter("carriage_x")))
		worst_drift = maxf(worst_drift,drift)
		var expected := (room._elapsed-clock)*SPEED
		distance += step
		trace.append({"pose":pose,"frame":times.size(),"ms":ms,"input_tick":input_tick,
			"probe_ms":(sim_start-last)*0.001,"sim_ms":(sim_end-sim_start)*0.001,
			"wait_process_ms":(process_start-sim_end)*0.001,"update_ms":(draw_start-process_start)*0.001,
			"submit_ms":(now-draw_start)*0.001,
			"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(viewport),
			"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(viewport),
			"pulse_ms":pulse_ms,"taken":take,"x":x,"step":step,"distance":distance,
			"expected_step":expected,"wrap":wrap,"drift":drift})
		if input_tick >= 0:
			trace.back()["piston_ready"] = piston_ready
			trace.back()["eye_x"] = eye.position.x
		if timed_view and input_tick >= 0:
			trace.back()["detail"] = {"select_us":timed_model.select_us,
				"build_us":timed_view.rebuild_us-timed_view.submit_us,
				"upload_us":timed_view.submit_us,"calls":timed_view.calls,"bytes":timed_view.sent}
		if paired:
			trace.back()["eye"] = [eye.position.x,eye.position.y,eye.position.z,eye.rotation.x,eye.rotation.y,eye.rotation.z]
		if not is_finite(drift) or drift > 0.00001:
			return _fail("Train reflection mismatch at %s frame %d, drift %.6f" % [pose,times.size(),drift],7)
		if no_train:
			if room.is_processing() or room.moving.can_process() or room.moving.is_visible_in_tree() or room._elapsed != 0.0 or x != 0.0 or step != 0.0 or drift != 0.0:
				return _fail("Train control changed during "+pose)
		elif not is_finite(step) or step <= 0 or absf(step-expected) > 0.00001:
			return _fail("Train motion discontinuity at %s frame %d" % [pose,times.size()])
		times.append(ms)
		clock = room._elapsed
		prev = x
		previous = last
		last = now
	if no_train:
		if not wraps.is_empty() or distance != 0 or pulses != (93 if pose=="sweep" else 0):
			return _fail("Unexpected control motion or input in "+pose)
	elif wraps.size() < 3 or distance < PITCH*3:
		return _fail("Fewer than three full train loops in "+pose)
	times.sort()
	report[pose] = {"frames":times.size(),"m_per_s":distance*1000000/(last-start),
		"start_us":start,"last_draw_us":last,
		"wraps_ms":wraps,"distance":distance,"p95":times[ceili(times.size()*0.95)-1],
		"p99":times[ceili(times.size()*0.99)-1],"max":times.back(),"drift":worst_drift,
		"decks":room.platform_decks.size(),"pulses":pulses}
	if paired:
		report[pose].erase("m_per_s")
		report[pose]["simulated_m_per_s"] = distance*HZ/PAIRED_FRAMES
	print(report[pose])
	if out.get_file().contains("shots"):
		get_viewport().get_texture().get_image().save_png(out+"/"+pose+".png")
	return true
