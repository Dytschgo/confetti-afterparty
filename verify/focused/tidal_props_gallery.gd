extends "res://verify/focused/room_gallery.gd"
## Fixed cameras on the small Tidal props: globe lamps, gallery bridge, reef
## ring, and the fish, jellyfish and tank frame inside the three games. Paper,
## HUD and clocks are out of the way, so two runs give the same picture.
##   python scripts/gpu_run.py -- --resolution 1600x900
##     --script res://verify/focused/tidal_props_gallery.gd --
##     --save-dir=<empty dir> --out=<dir> [--low] [--only=lamp,reef]
##     [--part=hall|0|1|2] (one half of the work, so parts can run side by side)
const PAPER_LAYER := preload("res://game/scale/view.gd").PAPER_LAYER
const CLOCK := 11.0
# name, eye, look-at, vertical field of view. Room metres.
const HALL := [
	["lamp_door", Vector3(-1.0,3.2,-9.0), Vector3(-1.95,3.5,-10.7), 30.0],
	["lamp_rail", Vector3(-9.2,1.75,7.0), Vector3(-10.35,1.15,8.82), 34.0],
	["lamp_pier", Vector3(-10.0,2.2,5.2), Vector3(-12.4,2.9,6.2), 42.0],
	["lamp_station", Vector3(0,1.64,6.4), Vector3(0,3.0,11.0), 60.0],
	["bridge", Vector3(2.6,1.9,-7.2), Vector3(-0.6,6.1,-10.4), 62.0],
	["bridge_close", Vector3(-1.2,5.0,-7.4), Vector3(0.6,6.2,-10.2), 48.0],
	["bridge_stair", Vector3(1.6,4.9,-7.7), Vector3(3.5,6.2,-10.3), 58.0],
	["bridge_end", Vector3(6.2,4.6,-7.9), Vector3(4.0,6.2,-10.5), 50.0],
	["bridge_top", Vector3(-3.3,7.9,-8.2), Vector3(0.5,6.3,-10.6), 60.0],
	["bridge_floor", Vector3(0,1.64,-3.6), Vector3(0,4.6,-10.5), 65.0],
	["reef_west", Vector3(-11.6,1.64,1.4), Vector3(-19.0,0.7,6.0), 58.0],
	["reef_east", Vector3(11.3,1.64,-2.6), Vector3(18.5,0.4,-7.5), 58.0],
	["reef_station", Vector3(3.3,1.64,9.8), Vector3(3.6,0.5,16.0), 58.0],
	["reef_north", Vector3(6.8,1.64,-8.4), Vector3(8.0,0.8,-16.0), 58.0],
	["reef_room", Vector3(-8.6,1.64,1.0), Vector3(-15.0,1.6,2.0), 75.0],
	["reef_above", Vector3(0,24.0,-2.0), Vector3(0,0,-18.0), 70.0],
]
var only: PackedStringArray = []
var part := ""


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--part="): part = a.trim_prefix("--part=")
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(2.0)
	_unpause()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_freeze()
	game.room._elapsed = 0.0
	game.room.advance_landmark(CLOCK)
	if part.is_empty() or part == "hall":
		for view: Array in HALL:
			await _view(game.room, view[0], view[1], view[2], view[3])
	for site in 3:
		if part.is_empty() or part.contains(str(site)):
			await _stage(site)
	quit()


func _freeze() -> void:
	game.set_process(false)
	game.set_physics_process(false)
	game.room.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for layer in game.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).hide()


func _view(host: Node3D, label: String, eye: Vector3, to: Vector3, fov: float, like: Camera3D = null) -> void:
	if not only.is_empty() and not Array(only).any(func(key: String) -> bool: return label.contains(key)):
		return
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.fov = fov
	camera.near = 0.05
	camera.far = 400.0
	if like:
		camera.environment = like.environment
		camera.cull_mask = like.cull_mask
	camera.cull_mask &= ~PAPER_LAYER
	camera.position = eye
	camera.basis = Basis.looking_at(to - eye)
	camera.make_current()
	await process_frame
	await process_frame
	await _shot(label, true)
	if like:
		like.make_current()
	camera.free()


func _stage(site: int) -> void:
	var arcade = game.arcade
	arcade._mask = (1 << site) - 1
	var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
	game.set_process(true)
	game.set_physics_process(true)
	_unpause()
	game.eye.make_current()
	game.eye.position = Vector3(stand.x, 1.64, stand.y)
	game.eye.look_at(arcade._floor.targets[site])
	await _wait(0.4)
	arcade.try_enter()
	var limit := Time.get_ticks_msec() + 8000
	while (arcade._opening != 0 or not arcade._attempt) and Time.get_ticks_msec() < limit:
		await process_frame
	if not arcade._attempt:
		print("TIDAL site %d did not open: %s" % [site, game.notice])
		return
	await _wait(0.3)
	_freeze()
	var stage = arcade._attempt._view
	var g = arcade._attempt.game
	stage.clock = CLOCK
	if site == 2:
		g.jelly_clock = 1.4
	stage.present(0.0)
	var lens: Camera3D = stage.camera
	await _shot("game%d" % site, true)
	if site == 1:
		await _view(stage, "tank_front", Vector3(0,3.4,9.6), Vector3(0,3.5,0), 44.0, lens)
		await _view(stage, "tank_corner", Vector3(6.6,2.3,4.9), Vector3(3.3,1.2,0.6), 44.0, lens)
		await _view(stage, "tank_top", Vector3(-6.4,7.4,4.6), Vector3(-3.4,5.8,0.4), 44.0, lens)
		await _view(stage, "tank_gauge", Vector3(3.7,1.1,3.6), Vector3(3.6,0.5,1.0), 44.0, lens)
		var f: Node3D = stage._back_fish[1]
		await _view(stage, "fish_pearl", f.position+Vector3(0.2,0.05,2.2), f.position, 34.0, lens)
		for level in [1, 2]:
			g.level = level
			g._load_round()
			stage.present(0.0)
			await _shot("game1_shell%d" % (level + 1), true)
	elif site == 0:
		for k in 3:
			var at: Vector3 = stage._schools[k].position
			await _view(stage, "fish_school%d" % k, at+Vector3(0.4,0.6,7.0), at, 34.0, lens)
			await _view(stage, "fish_school%d_far" % k, stage.EYE, at, 25.0, lens)
	else:
		for i in g.jelly_count():
			var at: Vector3 = stage._jellies[i].position
			await _view(stage, "jelly%d" % i, at+Vector3(0.4,2.6,2.6), at-Vector3(0,0.3,0), 40.0, lens)
		var side: Vector3 = stage._jellies[0].position
		await _view(stage, "jelly_side", side+Vector3(0.6,0.3,3.0), side-Vector3(0,0.3,0), 40.0, lens)
		var f: Node3D = stage._fish[2]
		await _view(stage, "fish_wreck", f.position+Vector3(0.3,0.9,1.5), f.position, 40.0, lens)
		for i in 3:
			g.sub = g.jelly_pos(i) + Vector2(0, 2.4)
			g.heading = 0.0
			stage._cam_ready = false
			stage.present(0.0)
			await _shot("game2_jelly%d" % i, true)
	arcade.leave()
	await _wait(0.4)
