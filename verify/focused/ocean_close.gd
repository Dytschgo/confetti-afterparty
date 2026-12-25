extends "res://verify/focused/room_gallery.gd"
## Fixed close views of the Ocean Terminal scenery with the paper hidden, and
## the wave ramp of the boat race. Needs the real renderer:
##   python scripts/gpu_run.py -- --resolution 1600x900 \
##     --script res://verify/focused/ocean_close.gd -- --save-dir=<empty dir> --out=<dir>
##     --room=4 [--views=31,70b,ramp] [--low]
const View = preload("res://game/scale/view.gd")
const VIEWS := {
	"31": [Vector3(6.75,1.64,-34.75),Vector3(4.15,2.25,-39.6)],
	"31b": [Vector3(11.2,1.64,-34.9),Vector3(14.4,2.25,-39.3)],
	"31c": [Vector3(5.6,1.64,-34.6),Vector3(4.6,2.0,-38.6)],
	"32": [Vector3(5.6,1.64,-32.6),Vector3(0.7,1.75,-34.5)],
	"32b": [Vector3(9.2,1.64,-36.6),Vector3(7.2,2.1,-39.6)],
	"32c": [Vector3(13.2,1.64,-33.2),Vector3(15.6,1.9,-36.9)],
	"32d": [Vector3(3.9,1.64,-31.6),Vector3(1.6,0.3,-31.9)],
	"33": [Vector3(-10.7,1.45,-2.62),Vector3(-13.6,1.25,-2.62)],
	"33b": [Vector3(-2.3,1.55,0.7),Vector3(-4.3,0.5,-0.4)],
	"33d": [Vector3(-11.4,1.5,-3.6),Vector3(-13.4,1.0,-2.2)],
	"70": [Vector3(4.2,1.64,-36.0),Vector3(-13.8,1.6,-49.8),42],
	"70b": [Vector3(3.6,1.64,-31.4),Vector3(0.6,-1.2,-30.2)],
	"70c": [Vector3(5.95,1.64,-25.4),Vector3(3.4,-0.7,-29.6)],
	"70d": [Vector3(-3.0,1.64,-22.4),Vector3(-13.0,2.0,-50.0)],
	"71": [Vector3(11.0,1.55,-16.4),Vector3(12.3,0.95,-17.7)],
	"71b": [Vector3(8.0,1.64,-20.6),Vector3(5.8,0.85,-21.2)],
	"71c": [Vector3(-10.4,1.64,-1.0),Vector3(-13.0,2.3,0.0)],
	"71d": [Vector3(9.3,1.64,-20.4),Vector3(10.6,1.05,-20.9)],
	"wide": [Vector3(0,1.64,6.5),Vector3(-3,2.6,-9)],
	"wide2": [Vector3(7.6,1.64,-21.0),Vector3(7.4,2.6,-36)],
	"wide3": [Vector3(-7.0,1.64,5.0),Vector3(-13,2.0,-3)],
}
var wanted: PackedStringArray = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--views="): wanted = a.trim_prefix("--views=").split(",")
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
	if wanted.is_empty() or "ramp" in wanted:
		await _race()
	for node in game.eye.get_children():
		if node is Node3D:
			node.hide()
	for layer in root.find_children("*","CanvasLayer",true,false):
		layer.hide()
	var lens := Camera3D.new()
	lens.fov = 62
	lens.cull_mask &= ~View.PAPER_LAYER
	root.add_child(lens)
	for label: String in VIEWS:
		if not wanted.is_empty() and label not in wanted:
			continue
		lens.look_at_from_position(VIEWS[label][0],VIEWS[label][1])
		lens.fov = VIEWS[label][2] if VIEWS[label].size()>2 else 62
		lens.make_current()
		game.process_mode = Node.PROCESS_MODE_DISABLED
		await _still(label)
	quit()


## Freeze the race at fixed points before, on and beyond a wave ramp.
func _race() -> void:
	var arcade = game.arcade
	_unpause()
	arcade._mask = 3
	var stand: Vector2 = arcade._floor.landmarks["site_2"]
	game.eye.position = Vector3(stand.x,game.eye.position.y,stand.y)
	game.eye.look_at(arcade._floor.targets[2])
	await _wait(0.2)
	arcade.try_enter()
	var limit := Time.get_ticks_msec() + 6000
	while arcade._opening != 0 and Time.get_ticks_msec() < limit:
		await process_frame
	await _wait(0.6)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	var a = arcade._attempt
	var trial = a.game
	var ramp: Vector2 = trial.feature_at(2)
	trial.score = 2
	trial.age = 3.0
	for i in 3:
		trial.rival_distance[i] = ramp.y + 14.0 + 6.0*i
	for step: Array in [["ramp_far",9.0,0.0],["ramp",4.3,1.4],["ramp_on",1.2,0.0]]:
		trial.distance = ramp.y - step[1]
		trial.boat_x = ramp.x + step[2]
		a._view.present(0.0)
		await _still(step[0])
	trial.distance = ramp.y - 8.0
	a._view.present(0.0)
	var camera: Camera3D = a._view.camera
	for side: Array in [["ramp_side",Vector3(4.4,1.5,2.6)],["ramp_back",Vector3(-2.6,1.6,-4.6)],["ramp_top",Vector3(0.6,2.0,5.0)]]:
		var focus := Vector3(ramp.x,0.15,-ramp.y+0.8)
		camera.position = focus + side[1]
		camera.basis = Basis.looking_at(-side[1])
		await _still(side[0])
	game.process_mode = Node.PROCESS_MODE_INHERIT
	arcade.leave()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(0.4)


func _still(label: String) -> void:
	for i in 4:
		await process_frame
	print("GALLERY room=%d view=%s draws=%d prims=%d" % [room,label,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	await _shot(label)
