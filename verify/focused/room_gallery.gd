extends SceneTree
## Same views of any room, before and after a change. Needs the real renderer:
##   python scripts/gpu_run.py -- --script res://verify/focused/room_gallery.gd -- \
##     --save-dir=<empty dir> --out=<dir> --room=<0..10> [--cast=<skill id>,...] [--shop] [--measure]
## Rooms 0..1 are the hotel, 2..10 the Grand Tour. Writes PNGs plus one
## "GALLERY" line per view; --measure adds a second of frame times to each
## (vsync off; run it with gpu_run.py --exclusive).
var out := ""
var save := ""
var room := 0
var casts: PackedStringArray = []
var shop := false
var measuring := false
var walk := false
var low := false
var game: Node
var journey
var times: Array[float] = []
var last := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--save-dir="): save = a.trim_prefix("--save-dir=")
		elif a.begins_with("--room="): room = int(a.trim_prefix("--room="))
		elif a.begins_with("--cast="): casts = a.trim_prefix("--cast=").split(",")
		elif a == "--shop": shop = true
		elif a == "--measure": measuring = true
		elif a == "--walk": walk = true
		elif a == "--low": low = true
	if out.is_empty() or save.is_empty():
		push_error("room_gallery needs --out and --save-dir")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	process_frame.connect(func() -> void:
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now)
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func _look(x: float, y: float) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(x, y)
	e.screen_relative = e.relative
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## The game pauses itself whenever another window takes focus.
func _unpause() -> void:
	if room >= 2 and not game.playing and not game.shopping:
		game._resume()


func _shot(label: String, measure := false) -> void:
	if measure:
		times.clear()
		await _wait(1.0 if measuring else 0.15)
		while times.is_empty(): # One stalled frame can outlast the wait.
			await process_frame
		var sorted := times.duplicate()
		sorted.sort()
		print("GALLERY room=%d view=%s p50=%.2f p95=%.2f max=%.2f draws=%d prims=%d vram_mb=%d" % [room, label,
				sorted[sorted.size() / 2], sorted[int(sorted.size() * 0.95)], sorted[-1],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("room%02d_%s.png" % [room, label]))
	await process_frame


func _prepare():
	var profile = load("res://game/campaign.gd").new()
	profile.open(save, true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819, profile.hotel_path)
	profile.check_hotel(hotel)
	var j = load("res://game/campaign/journey.gd").new()
	j.collection = true
	j.open(profile, hotel)
	j.begin()
	j.visited = 2047
	j.kit.cash = 475000000
	for item: Array in [["vacuum", 1], ["motor", 11], ["bag", 13], ["pull", 4]]:
		for i: int in item[1]:
			j.kit.buy(item[0])
	for id in casts:
		# "annihilator:3" stops at stage 3.
		for i in int(id.get_slice(":", 1)) if ":" in id else 6:
			j.kit.buy(id.get_slice(":", 0))
	if low:
		hotel.settings["low_graphics"] = true
	j._select(room)
	return j


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://main.tscn" if room < 2 else "res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(2.0)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(0.6) # The mode change itself drops a frame.
	print("GALLERY room=%d current=%d notice=%s" % [room, journey.current, str(game.get("notice"))])
	if not casts.is_empty() and not shop:
		_look(0, 145)
		for id in casts:
			journey.kit.equip_skill(0, id)
			_unpause()
			_look(170, 0)
			await _wait(0.3)
			_key(KEY_Q)
			for i in 4:
				await _wait(0.4)
				await _shot("%s_%d" % [id, i])
			await _wait(1.2)
	elif shop:
		_key(KEY_B)
		await _wait(0.8)
		await _shot("shop", measuring)
		var panel = game.pages.shop
		for id: String in panel._visible_ids():
			panel._rows[id].grab_focus()
			await _wait(0.4)
			await _shot("upgrade_" + id)
		panel._switch(true)
		for id: String in panel._visible_ids():
			panel._rows[id].grab_focus()
			await _wait(1.0)
			await _shot("skill_" + id, measuring)
			if panel._peek.visible:
				panel._toggle_next()
				await _wait(1.0)
				await _shot("skill_%s_next" % id)
	else:
		await _shot("start", true)
		if walk:
			var down := InputEventKey.new()
			down.keycode = KEY_W
			down.physical_keycode = KEY_W
			down.pressed = true
			Input.parse_input_event(down)
			Input.flush_buffered_events()
			for i in 4:
				await _wait(0.45)
				await _shot("walk%d" % i, true)
			down.pressed = false
			Input.parse_input_event(down)
			Input.flush_buffered_events()
		for i in 3:
			_unpause()
			_look(700, 0)
			await _wait(0.4)
			await _shot("turn%d" % (i + 1), true)
		_look(0, -160)
		await _wait(0.3)
		await _shot("up")
		_key(KEY_ESCAPE)
		await _wait(0.7)
		await _shot("pause")
	quit()
