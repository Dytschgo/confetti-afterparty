extends "res://verify/focused/works_shots.gd"
## The stand's card in every state, at four window sizes and with the largest text.


func _run() -> void:
	await _enter()
	valley.set_physics_process(false)
	valley.player_pos = valley.Layout.STAND + Vector3(0, 0, 2.4)
	valley._look()
	valley.shopping = true
	valley.hud.panel.hide()
	var both := {"tonic": true, "second_try": true}
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440)]:
		DisplayServer.window_set_size(size)
		await create_timer(0.3).timeout
		for text: float in [1.0, 1.3]:
			Options.change(self, host._settings, "text_size", text)
			var at := "%d_%s" % [size.x, "big" if text > 1.0 else "std"]
			valley.hud.open_help(90000000, valley.HELP, {})
			await _shot("help_buy_" + at, 0.15)
			valley.hud.open_help(21500000, valley.HELP, {"tonic": true}, "Could not save. Nothing was paid.")
			await _shot("help_short_" + at, 0.1)
			valley.hud.open_help(2319061, valley.HELP, {})
			await _shot("help_poor_" + at, 0.1)
			valley.hud.open_help(1250, valley.HELP, both)
			await _shot("help_both_" + at, 0.1)
	quit()
