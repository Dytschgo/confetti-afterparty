extends "res://verify/focused/room_gallery.gd"
## Fixed close views of the Ember Foundry scenery with the paper hidden. Needs
## the real renderer: python scripts/gpu_run.py -- --resolution 1600x900 \
##   --script res://verify/focused/foundry_close.gd -- --save-dir=<empty dir> --out=<dir>
##   --room=8 [--views=14,57b] [--drop] [--crane] [--low]
const View = preload("res://game/scale/view.gd")
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const VIEWS := {
	"14": [Vector3(18.75,1.8,9.0),Vector3(18.25,1.12,6.85)],
	"14b": [Vector3(-9.55,1.85,-10.2),Vector3(-10.1,1.2,-12.47)],
	"14c": [Vector3(-15.75,1.85,10.0),Vector3(-17.9,1.2,10.65)],
	"14d": [Vector3(20.3,1.7,8.3),Vector3(18.25,.95,6.85)],
	"14e": [Vector3(-12.0,1.75,-11.2),Vector3(-10.1,1.0,-12.47)],
	"14f": [Vector3(-16.6,2.35,11.9),Vector3(-17.9,1.2,10.65)],
	"15": [Vector3(0.4,1.64,-4.0),Vector3(0,4.95,-9.25)],
	"15b": [Vector3(-2.9,3.6,-6.9),Vector3(-1.5,5.0,-9.25)],
	"15c": [Vector3(0,1.64,3.5),Vector3(0,4.2,-9.25)],
	"16": [Vector3(3.2,3.3,6.6),Vector3(2.0,5.0,10.25)],
	"16b": [Vector3(1.0,1.64,3.8),Vector3(-1.0,4.6,10.4)],
	"16c": [Vector3(2.4,5.35,8.7),Vector3(1.75,4.95,10.25)],
	"56": [Vector3(-13.1,1.64,-14.6),Vector3(-16.9,3.2,-18.6)],
	"56b": [Vector3(-9.6,1.64,-18.7),Vector3(-12.2,3.6,-22.15)],
	"56c": [Vector3(-12.6,1.64,-19.5),Vector3(-17.2,4.2,-13.5)],
	"56d": [Vector3(-8.0,6.5,-10.0),Vector3(-14.2,3.4,-21.0)],
	"56e": [Vector3(-23.0,3.0,-24.0),Vector3(-16.0,3.6,-19.0)],
	"57": [Vector3(-24.9,2.0,11.43),Vector3(-36.78,1.0,11.43)],
	"57b": [Vector3(-24.9,2.0,14.4),Vector3(-36.0,1.2,17.6)],
	"57c": [Vector3(-29.5,2.4,14.0),Vector3(-36.6,1.9,17.4)],
	"58": [Vector3(4.2,2.6,-9.0),Vector3(0.3,4.3,-14)],
	"58b": [Vector3(0,1.64,-6.2),Vector3(0,4.4,-14)],
	"58c": [Vector3(6.9,1.9,-14.2),Vector3(0,4.0,-14)],
	"58d": [Vector3(1.7,4.6,-10.4),Vector3(-0.3,4.0,-14)],
	"fix1": [Vector3(-14.6,1.64,11.0),Vector3(-13.6,1.15,12.4)],
	"fix1b": [Vector3(21.3,1.64,2.5),Vector3(22.5,1.1,0.8)],
	"wide": [Vector3(0,1.64,6.5),Vector3(0,3.2,-9)],
	"wide2": [Vector3(5.0,1.64,-5.2),Vector3(-3,3.0,11)],
	"wide3": [Vector3(-14.0,1.64,8.0),Vector3(-26,2.4,12)],
	"wide4": [Vector3(-7.0,1.64,-10.4),Vector3(-12,3.0,-19)],
	"wide5": [Vector3(13.6,1.64,9.0),Vector3(20,2.4,4)],
}
var wanted: PackedStringArray = []
var drop := false
var crane := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--views="): wanted = a.trim_prefix("--views=").split(",")
		elif a == "--drop": drop = true
		elif a == "--crane": crane = true
	super()


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(2.0)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.forge.mask = 7
	if crane:
		await _crane()
	for node in game.eye.get_children():
		if node is Node3D:
			node.hide()
	for layer in root.find_children("*","CanvasLayer",true,false):
		layer.hide()
	var lens := _lens()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	var show = game.forge_show
	if drop:
		# The mould fills, falls and swings on one absolute clock.
		show.reveal(7)
		lens.look_at_from_position(VIEWS["15"][0],VIEWS["15"][1])
		var clock := 0.0
		for at: float in [0.35,0.7,1.0,1.2]:
			show.step(at-clock)
			clock = at
			await _shot("drop%d" % roundi(at*100))
	show._mask = 7
	show._ages[3] = 3.9
	show.step(0.2)
	for label: String in VIEWS:
		if not wanted.is_empty() and label not in wanted:
			continue
		lens.look_at_from_position(VIEWS[label][0],VIEWS[label][1])
		lens.make_current()
		await _wait(0.08)
		await _shot(label,true)
	quit()


func _lens() -> Camera3D:
	var lens := Camera3D.new()
	lens.fov = 62
	lens.cull_mask &= ~View.PAPER_LAYER
	root.add_child(lens)
	lens.make_current()
	return lens


## The magnet game: its own camera, then the beacon close up, dark and lit.
func _crane() -> void:
	var arcade = game.arcade
	arcade._mask = 3
	var stand: Vector2 = arcade._floor.landmarks["site_2"]
	game.eye.position = Vector3(stand.x,game.eye.position.y,stand.y)
	game.eye.look_at(arcade._floor.targets[2])
	await _wait(0.2)
	arcade.try_enter()
	var limit := Time.get_ticks_msec() + 6000
	while arcade._opening != 0 and Time.get_ticks_msec() < limit:
		await process_frame
	await _wait(1.0)
	await _shot("59_game",true)
	for layer in root.find_children("*","CanvasLayer",true,false):
		layer.hide()
	var lens := _lens()
	var stage: Node3D = arcade._attempt._view
	var foot := stage.to_global(Vector3(Trials.SEAT.x,Trials.FLOOR,-10.4))
	lens.look_at_from_position(foot+Vector3(-1.3,4.3,4.4),foot+Vector3(0,2.3,0))
	lens.fov = 44
	await _wait(0.2)
	await _shot("59",true)
	arcade._attempt.game.won = true
	for i in 90:
		stage.present(1.0/30.0)
	lens.look_at_from_position(foot+Vector3(-2.4,3.9,6.2),foot+Vector3(0,3.0,0))
	lens.fov = 48
	await _wait(0.1)
	await _shot("59_lit")
	lens.free()
	arcade.leave()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(0.4)
