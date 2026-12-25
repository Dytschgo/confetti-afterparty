extends "res://verify/focused/room_gallery.gd"
## Where the Aurora frame goes: GPU and CPU render time with one part hidden at
## a time, looking north from the entrance and west from the middle.
##   python scripts/gpu_run.py --exclusive --seconds 60 -- --resolution 3440x1440 \
##     --script res://verify/focused/aurora_cost.gd -- --save-dir=<empty> --out=<dir>
func _measure(label: String) -> void:
	var vp := root.get_viewport_rid()
	await _wait(0.12)
	times.clear()
	var gpu := []
	var cpu := []
	for i in 40:
		await process_frame
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
	for a in [gpu,cpu]: a.sort()
	var s := times.duplicate()
	s.sort()
	print("COST %-26s frame %.2f gpu %.2f cpu %.2f draws %d prims %.2fM" % [label,s[s.size()/2],gpu[20],cpu[20],
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)/1e6])

func _run() -> void:
	room = 7
	journey = _prepare()
	set_meta("journey_session",journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.5)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	game.automated = true
	var eye: Camera3D = game.eye
	for spot: Array in [["north",Vector3(0,1.75,8),0.0],["west",Vector3(12,3.4,-2),1.35]]:
		game.playing = false
		eye.position = spot[1]
		eye.rotation = Vector3(-0.12,spot[2],0)
		game.view.animate(0.01,eye.position)
		for i in 40:
			game.view.animate(0.01,eye.position)
		await _wait(0.3)
		await _shot("cost_"+spot[0])
		await _measure(spot[0]+" all")
		var mask := eye.cull_mask
		eye.cull_mask = mask & ~(1<<16)
		await _measure(spot[0]+" no paper")
		eye.cull_mask = mask
		var parts := []
		for node in game.room.get_children():
			if node is Node3D and node.visible:
				if node.name == "AuroraTerrace":
					for sub in node.get_children():
						if sub is Node3D and sub.visible: parts.append(sub)
				else:
					parts.append(node)
		for node: Node3D in parts:
			node.visible = false
			if spot[0] == "north":
				await _measure("- "+String(node.name).left(22))
			node.visible = true
	quit()
