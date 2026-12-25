extends "res://verify/focused/hitches.gd"
## The longest frames when the game starts straight in a hall, without the room
## card, and when a Lost & Found card opens for the first and the second time.
##   --room=<2..10>


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	over = 60.0
	var t := Time.get_ticks_msec()
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	while not game.playing and Time.get_ticks_msec()-t < 20000:
		await process_frame
		_unpause()
	counting = true
	part = "arrival"
	clock = Time.get_ticks_usec()
	await _wait(4.0)
	for lap in ["first find", "second find"]:
		await _next("rest", 0.5)
		part = lap
		game.finds.guest_key(game.lost_key.inspection_model(), game.tour.stage, 25, 0.5, false, true, false, false, "", true)
		await _wait(1.2)
		game.finds.current.dismiss()
		await _wait(0.5)
	var line := PackedStringArray()
	for name in worst:
		line.append("%s %.0f" % [name, worst[name]])
	print("HITCH room=%d WORST %s" % [room, ", ".join(line)])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()
