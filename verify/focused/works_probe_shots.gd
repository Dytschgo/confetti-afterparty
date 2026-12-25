extends "res://verify/focused/works_shots.gd"
## Free views of the Works: --view=label:x,y,z:x,y,z[:fov] (as often as needed),
## --armed=N finishes workshops first, --late lets their changes play out.


func _run() -> void:
	await _enter()
	valley.set_physics_process(false)
	for item in valley.get_children():
		if item is CanvasLayer:
			item.hide()
	valley.world.nozzle.hide()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--armed="):
			_finish_workshops(int(a.get_slice("=", 1)))
		if a == "--late":
			valley.player_pos = valley.Layout.SQUARE + Vector3(0, 0, 3)
			for i in 600:
				valley._physics_process(1.0 / 60.0)
			valley.world.nozzle.hide()
		if not a.begins_with("--view="):
			continue
		var bits := a.trim_prefix("--view=").split(":")
		var eye := bits[1].split_floats(",")
		var look := bits[2].split_floats(",")
		valley.camera.fov = float(bits[3]) if bits.size() > 3 else 75.0
		valley.camera.position = Vector3(eye[0], eye[1], eye[2])
		valley.camera.look_at(Vector3(look[0], look[1], look[2]), Vector3.UP)
		await _shot(bits[0], 0.15)
	quit()
