extends SceneTree
## Same views of any room, before and after a change. Needs the real renderer:
##   python scripts/gpu_run.py -- --script res://verify/focused/room_gallery.gd -- \
##     --save-dir=<empty dir> --out=<dir> --room=<0..10> [--cast=<skill id>,...] [--shop] [--measure]
## Rooms 0..1 are the hotel, 2..10 the Grand Tour. Writes PNGs plus one
## "GALLERY" line per view; --measure adds a second of frame times to each
## (vsync off; run it with gpu_run.py --exclusive).
const Staged = preload("res://verify/fixtures/staged_skills.gd")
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
var _captures := 0
var _capture_error := ""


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
	var image := root.get_texture().get_image()
	var file := out.path_join("room%02d_%s.png" % [room, label])
	if not image or image.is_empty() or image.save_png(file) != OK:
		# The gallery owns the exit code. A later quit() can override quit(1)
		# issued during frame_post_draw, even on the very last shot.
		_capture_error = "could not capture " + file
	else:
		_captures += 1
	await process_frame


func _freeze_props() -> void:
	game.set_process(false)
	game.set_physics_process(false)
	game.room.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for layer: CanvasLayer in game.find_children("*", "CanvasLayer", true, false):
		layer.hide()


## Fixed prop cameras share the first-visit checks from games_open_close.
## The caller supplies that script because it also extends room_gallery.
func _run_props(games: Script, sites: Array[int], hall_views: Callable, stage_views: Callable) -> void:
	var fault := await _capture_props(games, sites, hall_views, stage_views)
	if fault:
		printerr("FAULT gallery room=%d %s" % [room, fault])
	if game:
		# A short filter can finish while the overlay still holds a threaded
		# menu load. Let it collect the script before freeing the hall.
		if game.pages:
			await games.wait_for(self, func(): return game.pages.menus != null, 5000)
			await process_frame # The overlay finishes on the frame after adding the menus.
		game.process_mode = Node.PROCESS_MODE_DISABLED
		game.queue_free()
		await process_frame
	quit(1 if fault else 0)


func _capture_props(games: Script, sites: Array[int], hall_views: Callable, stage_views: Callable) -> String:
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(out):
		return "needs a renderer and output directory " + out
	journey = _prepare()
	if not journey:
		return "could not prepare the journey"
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	if not await games.wait_for(self, func():
			return game.ready_to_save and game.playing and game.journey.current == room and game.arcade != null):
		return "hall did not become playable"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_freeze_props()
	await hall_views.call()
	if _capture_error:
		return _capture_error
	var arcade = game.arcade
	for site in sites:
		# The hall accepts the opening save in _process. Keep physics and
		# the room clock frozen so loading time cannot change the pose.
		game.set_process(true)
		_unpause()
		game.eye.make_current()
		if not games.approach(game, site):
			return "site=%d missing entrance" % site
		await process_frame
		if not await games.enter(self, arcade, site, true):
			return "site=%d did not open through the guide, stage=%d here=%d prompt='%s' notice='%s'" % [
					site, arcade._opening, arcade._here(), arcade.prompt(), game.notice]
		var camera := root.get_camera_3d()
		if not camera or not arcade._attempt.is_ancestor_of(camera):
			return "site=%d missing game camera" % site
		_freeze_props()
		var before := _captures
		await stage_views.call(site)
		if not games.playable(arcade) or arcade._site != site:
			return "site=%d closed during capture, stage=%d" % [site, arcade._opening]
		arcade.leave()
		if not await games.wait_for(self, games.returned.bind(game), 5000):
			return "site=%d did not return to the hall, save_failed=%s" % [site, game.save_failed]
		if _capture_error or _captures == before:
			return "site=%d %s" % [site, _capture_error if _capture_error else "no views captured"]
		print("PROPS room=%d site=%d playable=true returned=true shots=%d" % [room, site, _captures - before])
	return "" if _captures else "no views matched the requested filters"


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
	j.kit.cash = 700000000
	if not Staged.equipment(j,{"vacuum":1,"motor":11,"bag":13,"pull":4}):
		return null
	var levels := {}
	for index in casts.size():
		# Strip the level before equipping and before naming the PNG.
		var spec := casts[index]
		var id := spec.get_slice(":",0)
		if id not in Staged.Ring.ACTIVES and id != "find":
			push_error("Unknown active skill for --cast: "+id)
			return null
		levels[id] = int(spec.get_slice(":",1)) if ":" in spec else Staged.Ring.limit(id)
		casts[index] = id
	if not levels.is_empty() and not Staged.prepare(j,levels):
		push_error("Could not stage the requested gallery build")
		return null
	if low:
		hotel.settings["low_graphics"] = true
	j._select(room)
	return j


func _run() -> void:
	journey = _prepare()
	if not journey:
		quit(1)
		return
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
			# Opening Supplies normally commits each changed hall before a
			# socket change. A direct gallery cast must do the same.
			if id != "find" and ((room >= 2 and not game._checkpoint()) or not journey.fit_skill(id,0)):
				push_error("Could not equip "+id)
				quit(1)
				return
			_unpause()
			_look(170, 0)
			await _wait(0.3)
			_key(KEY_F if id == "find" else KEY_Q)
			for i in 4:
				await _wait(0.4)
				await _shot("%s_%d" % [id, i])
			if (id == "find" and not game.scan.visible) or (id != "find" and journey.kit.belt.ready(id)):
				push_error("Gallery did not capture a successful cast of "+id)
				quit(1)
				return
			print("GALLERY cast=",id," level=",journey.kit.level(id))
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
		panel.open_tree("find")
		for id: String in ["find"] + Staged.Ring.ACTIVES + Staged.Ring.PASSIVES:
			panel._tree.select(id,true)
			panel._tree.detail.set_mode(false)
			await _wait(0.4)
			await _shot("skill_" + id, measuring)
			if id != "find":
				panel._tree.detail.set_mode(true)
				await _wait(0.4)
				await _shot("skill_%s_boss" % id)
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
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.queue_free()
	await process_frame
	await create_timer(0.4).timeout
	quit()
