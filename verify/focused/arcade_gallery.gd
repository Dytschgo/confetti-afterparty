extends "res://verify/focused/room_gallery.gd"
## Opens a venue's three games from their consoles and photographs each prompt,
## opening card and stage. Needs the real renderer: python scripts/gpu_run.py --
##   --script res://verify/focused/arcade_gallery.gd -- --save-dir=<empty dir>
##   --out=<dir> --room=<4|5|6|8|9|10>


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(2.0)
	_unpause()
	var arcade = game.arcade
	if game.forge:
		game.forge.mask = 7
	for site in 3:
		_unpause()
		arcade._mask = (1 << site) - 1
		var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
		game.eye.position = Vector3(stand.x, game.eye.position.y, stand.y)
		game.eye.look_at(arcade._floor.targets[site])
		await _wait(0.4)
		await _shot("game%d_prompt" % site)
		arcade.try_enter()
		await _wait(0.05)
		await _shot("game%d_opening" % site)
		var limit := Time.get_ticks_msec() + 6000
		while arcade._opening != 0 and Time.get_ticks_msec() < limit:
			await process_frame
		if not arcade._attempt:
			print("ARCADE room=%d site=%d did not open: %s" % [room, site, game.notice])
			continue
		await _wait(1.2)
		await _shot("game%d" % site, true)
		arcade.leave()
		await _wait(0.4)
	quit()
