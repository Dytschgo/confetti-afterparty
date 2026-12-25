extends "res://verify/focused/room_gallery.gd"
## Opens a venue's three games, holds real keys in each for a few seconds and
## leaves in the middle, twice. A script error ends the run. Needs the renderer:
##   python scripts/gpu_run.py -- --script res://verify/focused/games_open_close.gd -- \
##     --save-dir=<empty dir> --out=<dir> --room=<4|5|6|8|9|10>
const HELD := [[KEY_W], [KEY_SPACE, KEY_D], [KEY_A, KEY_W], [KEY_E, KEY_S]]


func _hold(keys: Array, down: bool) -> void:
	for code: Key in keys:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.0)
	_unpause()
	var arcade = game.arcade
	if game.forge:
		game.forge.mask = 7
	for site in 3:
		for turn in 2:
			_unpause()
			arcade._mask = (1 << site) - 1
			var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
			game.eye.position = Vector3(stand.x, game.eye.position.y, stand.y)
			game.eye.look_at(arcade._floor.targets[site])
			await _wait(0.2)
			arcade.try_enter()
			var limit := Time.get_ticks_msec() + 6000
			while arcade._opening != 0 and Time.get_ticks_msec() < limit:
				await process_frame
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			var opened: bool = arcade._attempt != null
			for keys: Array in HELD:
				_hold(keys, true)
				await _wait(0.6 if turn == 0 else 0.15)
				_hold(keys, false)
			if turn == 0:
				await _shot("play%d" % site)
			if arcade.active():
				arcade.leave()
			await _wait(0.3)
			print("GAMES room=%d site=%d turn=%d opened=%s closed=%s" % [room, site, turn, opened, not arcade.active()])
	quit()
