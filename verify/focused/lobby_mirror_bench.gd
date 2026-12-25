extends "res://verify/focused/room_gallery.gd"
## What the Lobby's mirrors cost: the picture's own time on the graphics card and
## on the processor, and whole frames with and without them. Run it alone:
##   python scripts/gpu_run.py --exclusive -- --script res://verify/focused/lobby_mirror_bench.gd -- \
##     --save-dir=<empty dir> --out=<dir>
const SPOTS := {"near": [5.4, 2.0, -90.0], "two": [-6.0, -2.0, -90.0], "south": [0.0, 1.0, 180.0], "none": [3.0, 0.0, 90.0]}


func _frames(seconds: float) -> float:
	times.clear()
	await _wait(seconds)
	var sorted := times.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(2.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	game.set_physics_process(false)
	var mirrors = game.lobby._mirrors
	for label: String in SPOTS:
		var at: Array = SPOTS[label]
		game.ledger.position = Vector3(at[0], 0, at[1])
		game.ledger.yaw = deg_to_rad(at[2])
		game.ledger.pitch = 0.0
		game.update_pose()
		mirrors.set_quality(false)
		await _wait(0.4)
		var gpu := 0.0
		var cpu := 0.0
		var ports := 0
		for pane in mirrors._panes:
			if pane.port and pane.drawn:
				ports += 1
				RenderingServer.viewport_set_measure_render_time(pane.port.get_viewport_rid(), true)
		await _wait(0.6)
		for pane in mirrors._panes:
			if pane.port and pane.drawn:
				gpu = maxf(gpu, RenderingServer.viewport_get_measured_render_time_gpu(pane.port.get_viewport_rid()))
				cpu = maxf(cpu, RenderingServer.viewport_get_measured_render_time_cpu(pane.port.get_viewport_rid()))
		var pairs := []
		for i in 4:
			mirrors.set_process(true)
			var on := await _frames(0.8)
			mirrors.set_process(false)
			pairs.append([on, await _frames(0.8)])
		pairs.sort_custom(func(a, b): return a[0] - a[1] < b[0] - b[1])
		var middle: Array = pairs[2]
		print("MIRRORS %s: %d in view, one picture gpu %.3f ms cpu %.3f ms, frame %.3f ms with and %.3f ms without" % [label, ports, gpu, cpu, middle[0], middle[1]])
	quit()
