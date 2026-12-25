extends "res://verify/focused/works_gallery.gd"
## The Works from fixed places, and its frame times. Needs the real renderer:
##   python scripts/gpu_run.py --seconds 60 -- --resolution 1920x1080 \
##     --script res://verify/focused/works_shots.gd -- --save-dir=<new> --out=<dir> [--low]
## --timing (with --exclusive) measures instead of photographing.
## --only=<label part> takes some of the views.
const Options = preload("res://game/options.gd")
var only := ""
var times: Array[float] = []
var _last := 0
var _steps := 0
var step_frames: Array[float] = [] # Frames that held a game step.
var valley


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	times.append((now - _last) / 1000.0)
	if Engine.get_physics_frames() != _steps:
		_steps = Engine.get_physics_frames()
		step_frames.append(times[-1])
	_last = now
	return false


func _view(label: String, at: Vector3, look: Vector3, plain := false) -> void:
	if not only.is_empty() and not label.contains(only):
		return
	valley.player_pos = at
	var v := look - (at + Vector3.UP * 1.73)
	valley._yaw = atan2(-v.x, -v.z)
	valley._pitch = atan2(v.y, Vector2(v.x, v.z).length())
	valley._velocity = Vector3.ZERO
	valley._look()
	valley.hud.visible = not plain
	valley.world.nozzle.visible = not plain
	await _shot(label, 0.35)
	valley.hud.visible = true
	print("VIEW %s draws=%d prims=%d" % [label,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _line(label: String) -> void:
	var s := times.duplicate()
	s.sort()
	var held := step_frames.duplicate()
	held.sort()
	print("STEP part=%s frames=%d p50=%.2f p95=%.2f physics=%.2f process=%.2f" % [label, held.size(), held[held.size() / 2], held[int(held.size() * 0.95)],
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	print("WORKS part=%s n=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f draws=%d prims=%d vram=%d size=%s" % [label, s.size(),
		s[s.size() / 2], s[int(s.size() * 0.95)], s[int(s.size() * 0.99)], s[-1],
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, root.size])


func _measure(label: String, at: Vector3, work: bool) -> void:
	valley.player_pos = at
	valley._yaw = 0.0
	valley._pitch = -0.3 if work else 0.02
	await create_timer(0.4).timeout
	times.clear()
	step_frames.clear()
	valley._suction = work
	if work:
		valley._keys[KEY_W] = true
	for i in 72:
		if not work:
			valley._yaw += TAU / 72.0
		await create_timer(0.05).timeout
	_line(label)
	valley._suction = false
	valley._keys.clear()


## What a part of the picture costs: the same turn with one thing switched off,
## in one run, with the untouched valley first and last.
func _trials() -> void:
	var sun: DirectionalLight3D
	for light in valley.find_children("*", "DirectionalLight3D", true, false):
		if light.shadow_enabled:
			sun = light
	var lamps: Array = (valley.find_children("*", "SpotLight3D", true, false) + valley.find_children("*", "OmniLight3D", true, false)).filter(func(l): return l.shadow_enabled)
	var paper: Array = valley.banks.find_children("*", "GeometryInstance3D", true, false)
	var casting := paper.filter(func(v): return v.cast_shadow != 0)
	print("TRIAL lamps=%d paper=%d casting=%d range=%.0f" % [lamps.size(), paper.size(), casting.size(), sun.directional_shadow_max_distance])
	var far := sun.directional_shadow_max_distance
	var spot := Vector3(0, 0, 40) if "--bank" in OS.get_cmdline_user_args() else valley.ARRIVAL as Vector3
	await _measure("plain", spot, false)
	sun.shadow_enabled = false
	await _measure("no_sun_shadow", spot, false)
	sun.shadow_enabled = true
	for l in lamps: l.shadow_enabled = false
	await _measure("no_lamp_shadow", spot, false)
	for l in lamps: l.shadow_enabled = true
	for v in casting: v.cast_shadow = 0
	await _measure("paper_casts_none", spot, false)
	for v in casting: v.cast_shadow = 1
	sun.directional_shadow_max_distance = 70
	await _measure("shadow_70m", spot, false)
	sun.directional_shadow_max_distance = far
	valley.banks.hide()
	await _measure("no_paper", spot, false)
	valley.banks.show()
	await _measure("plain_again", spot, false)


func _enter() -> void:
	var journey := _finished_aurora()
	journey.kit.cash = 90000000
	for id in ["vacuum", "motor", "motor", "motor", "motor", "motor", "motor", "motor", "motor", "motor", "motor", "motor", "speed", "speed", "wide", "wide", "pull", "pull", "pull"]:
		journey.kit.buy(id)
	set_meta("factory_launch", {"mode": "valley", "save_dir": save, "confetti": 0, "low": "--low" in OS.get_cmdline_user_args(),
		"reduced": "--reduced" in OS.get_cmdline_user_args(), "journey": journey, "campaign_return": true})
	host = load("res://game/factory/factory_host.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await create_timer(1.5).timeout
	valley = host._active
	while valley == null or not valley.is_node_ready():
		await create_timer(0.2).timeout
		valley = host._active
	valley._pause(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _finish_workshops(n: int) -> void:
	while valley.armed < n:
		valley._arm(valley.world.factories[valley.armed])
		if "quiet" in valley.world.factories[0]:
			valley.world.factories[valley.armed - 1].settle(valley._clock)
			valley.world.factories[valley.armed - 1].quiet = 5.9


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	await _enter()
	if "--timing" in OS.get_cmdline_user_args():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if "--trials" in OS.get_cmdline_user_args():
			await _trials()
			quit()
			return
		await _measure("arrival_turn", valley.ARRIVAL, false)
		await _measure("arrival_work", valley.ARRIVAL, true)
		await _measure("bank_turn", Vector3(0, 0, 40), false)
		await _measure("square_turn", Vector3(0, 0, 17), false)
		await _measure("mill_turn", Vector3(16, 0, -12), false)
		quit()
		return
	await _shot("a_arrival", 0.2)
	await _view("b_arrival_plain", valley.ARRIVAL, Vector3(0, 12, -40), true)
	await _view("c_bank", Vector3(4, 0, 44), Vector3(0, 9, -30))
	await _view("d_square", Vector3(0, 0, 18), Vector3(0, 16, -90))
	await _view("e_mill0", Vector3(-30, 0, 12), Vector3(-48, 9, -16))
	await _view("f_mill2", Vector3(8, 0, 9), Vector3(18, 9, -16))
	await _view("g_back", Vector3(0, 0, 14), Vector3(0, 6, 70), true)
	await _view("h_side", Vector3(-40, 0, 46), Vector3(20, 6, 10), true)
	for n in range(1, 5):
		_finish_workshops(n)
		await create_timer(0.2).timeout
		await _view("k_armed%d" % n, Vector3(0, 0, 40), Vector3(0, 14, -60))
	quit()
