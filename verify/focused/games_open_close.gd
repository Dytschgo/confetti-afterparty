extends "res://verify/focused/room_gallery.gd"
## Opens a venue's three games, holds real keys in each for a few seconds and
## leaves in the middle, twice. Check both first visits and returns. Needs the renderer:
##   python scripts/gpu_run.py -- --script res://verify/focused/games_open_close.gd -- \
##     --save-dir=<empty dir> --out=<dir> --room=<4|5|6|8|9|10>
const HELD := [[KEY_W], [KEY_SPACE, KEY_D], [KEY_A, KEY_W], [KEY_E, KEY_S]]
const Arcade = preload("res://game/scale/activities/venue_arcade.gd")
const Controls = preload("res://game/controls.gd")


## Shared with menu_gallery. Loading can span many rendered frames, and a
## first visit stops at GUIDE until the player explicitly starts the game.
static func wait_for(tree: SceneTree, ready: Callable, timeout_ms := 30000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not ready.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await tree.process_frame
	return true


static func approach(hall, site: int) -> bool:
	var arcade = hall.arcade
	var landmark := "site_%d" % site
	if not arcade or not arcade._mapped() or not arcade._floor.landmarks.has(landmark):
		return false
	if hall.forge:
		hall.forge.mask = Arcade.Record.ALL
	arcade._mask = (1 << site) - 1
	var stand: Vector2 = arcade._floor.landmarks[landmark]
	hall.eye.position = Vector3(stand.x, 1.64 + hall.field.footing(stand), stand.y)
	hall.eye.look_at(arcade._floor.targets[site])
	return true


static func playable(arcade) -> bool:
	return arcade._opening == Arcade.Opening.IDLE and arcade._guide == null and arcade._attempt != null \
			and arcade._attempt.can_process() and Controls.scope == "arcade"


static func enter(tree: SceneTree, arcade, site: int, first: bool, capture_guide := Callable()) -> bool:
	if arcade.active() or not arcade.try_enter() or not arcade.active() or arcade._site != site:
		return false
	if not await wait_for(tree, func(): return arcade._opening in [Arcade.Opening.GUIDE, Arcade.Opening.IDLE]):
		return false
	if not arcade._attempt or (arcade._guide != null) != first:
		return false
	if first:
		if not arcade._guide_first or not arcade._guide.is_visible_in_tree():
			return false
		if capture_guide.is_valid():
			await capture_guide.call()
		for down in [true, false]:
			Input.parse_input_event(Controls.make(KEY_ENTER, down))
		Input.flush_buffered_events()
	return await wait_for(tree, playable.bind(arcade), 5000)


static func returned(hall) -> bool:
	return not hall.arcade.active() and hall.arcade._guide == null and hall.playing \
			and hall.eye.current and not hall.save_failed and Controls.scope == "rooms"


func _fail(reason: String) -> void:
	printerr("FAULT games room=%d: %s" % [room, reason])
	quit(1)


func _hold(keys: Array, down: bool) -> void:
	for code: Key in keys:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(out) or not Arcade.available(room):
		_fail("needs a renderer, output directory and room with games")
		return
	journey = _prepare()
	if not journey:
		_fail("could not prepare the journey")
		return
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	if not await wait_for(self, func(): return game.ready_to_save and game.playing and game.arcade != null):
		_fail("hall did not become playable")
		return
	var arcade = game.arcade
	for site in 3:
		for turn in 2:
			_unpause()
			var label := "site=%d turn=%d" % [site, turn]
			if not approach(game, site):
				_fail(label + " missing entrance")
				return
			await process_frame
			if not await enter(self, arcade, site, turn == 0):
				_fail("%s opened=false stage=%d %s" % [label, arcade._opening, arcade.prompt()])
				return
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			for keys: Array in HELD:
				_hold(keys, true)
				await _wait(0.6 if turn == 0 else 0.15)
				_hold(keys, false)
				if not playable(arcade):
					_fail(label + " closed during play")
					return
			if turn == 0:
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				var file := out.path_join("room%02d_play%d.png" % [room, site])
				if not image or image.is_empty() or image.save_png(file) != OK:
					_fail("could not capture " + file)
					return
			_key(KEY_ESCAPE)
			if not await wait_for(self, returned.bind(game), 5000):
				_fail(label + " closed=false")
				return
			print("GAMES room=%d %s opened=true closed=true" % [room, label])
	quit()
