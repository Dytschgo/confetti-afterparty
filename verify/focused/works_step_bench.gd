extends "res://verify/focused/works_shots.gd"
## What one 60 Hz step of the Works costs, part by part. Runs without a window.


func _run() -> void:
	await _enter()
	valley.set_physics_process(false)
	for part in ["advance", "move", "near", "hud", "redraw", "all"]:
		var spent := 0
		for i in 200:
			var at := Time.get_ticks_usec()
			match part:
				"advance": valley.world.advance(1.0 / 60.0, valley._clock)
				"move": valley._move(1.0 / 60.0)
				"near":
					valley._hear_mill()
					valley._quiet_mills()
				"hud": valley._update_hud()
				"redraw": valley.hud.notification(CanvasItem.NOTIFICATION_DRAW)
				"all": valley._physics_process(1.0 / 60.0)
			spent += Time.get_ticks_usec() - at
			if i % 20 == 0:
				await process_frame
		print("STEP %s %.3f ms" % [part, spent / 200000.0])
	quit()
