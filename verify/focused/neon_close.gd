extends "res://verify/focused/room_gallery.gd"
## Fixed close views of the Neon Arena scenery with the paper hidden. Needs the
## real renderer: python scripts/gpu_run.py -- --resolution 1600x900 \
##   --script res://verify/focused/neon_close.gd -- --save-dir=<empty dir> --out=<dir>
##   --room=5 [--views=11,55b] [--games] [--low]
const View = preload("res://game/scale/view.gd")
const VIEWS := {
	"11": [Vector3(1.9,1.64,-16.7),Vector3(-0.25,1.45,-14.0)],
	"11b": [Vector3(3.2,1.64,-15.25),Vector3(3.45,1.35,-14.0)],
	"11c": [Vector3(5.6,1.64,-16.9),Vector3(-1.5,1.9,-13.9)],
	"12": [Vector3(20.6,2.3,4.1),Vector3(21.1,2.75,8.9)],
	"12b": [Vector3(17.6,1.64,4.3),Vector3(20.6,2.9,8.0)],
	"12c": [Vector3(-9.6,3.6,3.6),Vector3(-8.0,5.4,12.0)],
	"13": [Vector3(-8.7,1.64,-6.3),Vector3(-7.15,2.75,-10.7)],
	"13b": [Vector3(-9.6,1.64,-8.6),Vector3(-6.8,1.9,-10.5)],
	"13c": [Vector3(8.9,1.64,-13.6),Vector3(7.3,2.6,-10.6)],
	"53": [Vector3(6.0,2.15,-6.9),Vector3(4.5,1.65,-9.6)],
	"53b": [Vector3(-4.6,2.0,-6.8),Vector3(-4.55,1.45,-9.2)],
	"53c": [Vector3(4.1,1.75,-7.15),Vector3(5.7,1.5,-9.6)],
	"54": [Vector3(-15.8,1.9,-3.0),Vector3(-18.1,1.65,-0.7)],
	"54b": [Vector3(-14.4,1.64,1.7),Vector3(-18.0,1.6,-0.6)],
	"55": [Vector3(18.6,1.75,4.9),Vector3(20.4,1.75,0.9)],
	"55b": [Vector3(13.7,1.75,1.9),Vector3(20.4,1.9,-0.7)],
	"55c": [Vector3(20.2,4.6,4.9),Vector3(20.6,1.8,-0.6)],
	"55d": [Vector3(13.3,3.4,-0.5),Vector3(20.6,1.7,-0.5)],
	"55e": [Vector3(26.9,2.3,-3.6),Vector3(23.0,2.8,-0.4)],
	"fix1": [Vector3(-8.25,1.75,-6.75),Vector3(-7.45,1.42,-8.5)],
	"fix1b": [Vector3(-9.9,1.64,-13.4),Vector3(-12.2,1.1,-11.9)],
	"fix2": [Vector3(-4.6,1.64,2.6),Vector3(-6.2,2.2,11.0)],
	"fix2b": [Vector3(3.0,1.64,5.4),Vector3(7.4,1.9,11.0)],
	"wide": [Vector3(0,1.64,6.5),Vector3(0,3.2,-9)],
	"arch": [Vector3(6.4,1.7,-4.6),Vector3(9.5,4.6,-10.7)],
	"arch2": [Vector3(12.0,3.6,-7.2),Vector3(9.4,5.0,-10.7)],
	"arch3": [Vector3(9.5,2.0,-14.6),Vector3(9.4,5.0,-10.7)],
	"desk0": [Vector3(-4.55,1.6,-5.4),Vector3(-4.55,0.9,-7.5)],
	"desk0l": [Vector3(-6.3,1.6,-6.0),Vector3(-4.55,0.9,-7.5)],
	"desk0r": [Vector3(-2.8,1.6,-6.0),Vector3(-4.55,0.9,-7.5)],
	"desk1": [Vector3(-12.4,1.6,-0.5),Vector3(-14.5,0.9,-0.5)],
	"desk1l": [Vector3(-13.0,1.6,1.2),Vector3(-14.5,0.9,-0.5)],
	"desk1r": [Vector3(-13.0,1.6,-2.2),Vector3(-14.5,0.9,-0.5)],
	"desk2": [Vector3(12.4,1.6,-0.5),Vector3(14.5,0.9,-0.5)],
	"desk2l": [Vector3(13.0,1.6,-2.2),Vector3(14.5,0.9,-0.5)],
	"desk2r": [Vector3(13.0,1.6,1.2),Vector3(14.5,0.9,-0.5)],
	"wide2": [Vector3(5.0,1.64,-5.2),Vector3(-3,3.0,11)],
}
var wanted: PackedStringArray = []
var games := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--views="): wanted = a.trim_prefix("--views=").split(",")
		elif a == "--games": games = true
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
	if games:
		await _play()
	for node in game.eye.get_children():
		if node is Node3D:
			node.hide()
	for layer in root.find_children("*","CanvasLayer",true,false):
		layer.hide()
	var lens := Camera3D.new()
	lens.fov = 62
	lens.cull_mask &= ~View.PAPER_LAYER
	root.add_child(lens)
	lens.make_current()
	for label: String in VIEWS:
		if not wanted.is_empty() and label not in wanted:
			continue
		lens.look_at_from_position(VIEWS[label][0],VIEWS[label][1])
		lens.make_current()
		game.process_mode = Node.PROCESS_MODE_DISABLED
		await _wait(0.08)
		await _shot(label,true)
	quit()


## Drums, karts and pinball behind their own cameras.
func _play() -> void:
	var arcade = game.arcade
	for site in 3:
		_unpause()
		arcade._mask = (1 << site) - 1
		var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
		game.eye.position = Vector3(stand.x,game.eye.position.y,stand.y)
		game.eye.look_at(arcade._floor.targets[site])
		await _wait(0.2)
		arcade.try_enter()
		var limit := Time.get_ticks_msec() + 6000
		while arcade._opening != 0 and Time.get_ticks_msec() < limit:
			await process_frame
		await _wait(1.0)
		await _shot("game%d" % site,true)
		arcade.leave()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await _wait(0.3)
