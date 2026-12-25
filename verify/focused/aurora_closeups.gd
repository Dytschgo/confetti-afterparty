extends "res://verify/focused/room_gallery.gd"
## Fixed close views of the Aurora hall: south pavilion, terrace lamps,
## balustrades, barometer, flower boxes, ice arch and light beams. Paper and
## HUD are hidden. Same options as room_gallery.gd, plus --only=<label>,... .
##   python scripts/gpu_run.py -- --script res://verify/focused/aurora_closeups.gd -- \
##     --save-dir=<empty dir> --out=<dir>
const PaperView = preload("res://game/scale/view.gd")
## label, eye, target, field of view, in hall metres.
const VIEWS := [
	["6", Vector3(-3.3,1.75,6.9), Vector3(-3.7,2.25,11), 62.0],
	["6_hall", Vector3(0,1.75,0.5), Vector3(0,2.3,11), 75.0],
	["6_east", Vector3(4.2,1.75,5.6), Vector3(7.4,2.2,11), 66.0],
	["6_west", Vector3(-5.2,1.75,6.0), Vector3(-7.8,2.2,11), 66.0],
	["6_roof", Vector3(-6.5,3.0,5.5), Vector3(-3.7,4.3,11), 46.0],
	["6_close", Vector3(-5.3,1.7,9.3), Vector3(-3.6,1.9,11), 60.0],
	["44", Vector3(-17.9,1.72,-0.75), Vector3(-19.2,1.12,-2.3), 40.0],
	["44_pass", Vector3(17.6,2.4,-12.6), Vector3(16.3,2.75,-16.2), 45.0],
	["44_stair", Vector3(-14.55,1.7,-20.33), Vector3(-17.27,2.2,-22.6), 46.0],
	["45", Vector3(-18.6,2.05,0.1), Vector3(-19.7,0.4,-4.0), 60.0],
	["45_rim", Vector3(-23.2,1.62,1.6), Vector3(-25.2,0.75,4.3), 58.0],
	["45_long", Vector3(-27.6,1.62,-1.6), Vector3(-26.2,0.6,8.5), 66.0],
	["46", Vector3(2.2,1.7,-23.6), Vector3(1.0,1.95,-27.45), 58.0],
	["46_dial", Vector3(0.7,1.7,-25.3), Vector3(1.0,2.1,-27.45), 60.0],
	["47", Vector3(-17.35,1.35,-15.5), Vector3(-18.9,0.35,-18.1), 58.0],
	["47_stair", Vector3(-14.6,1.7,-12.7), Vector3(-19.5,2.6,-17.6), 70.0],
	["fix1", Vector3(9.0,1.7,-6.1), Vector3(18.2,4.6,-13.0), 66.0],
	["fix1_in", Vector3(14.8,1.7,-10.4), Vector3(18.6,5.0,-13.4), 80.0],
	["fix1_out", Vector3(27.3,1.7,-19.5), Vector3(18.2,4.6,-13.0), 66.0],
	["board", Vector3(3.71,1.7,6.6), Vector3(3.71,2.5,10.2), 50.0],
	["board_side", Vector3(6.3,2.6,8.6), Vector3(3.9,2.9,10.2), 42.0],
	["board_west", Vector3(1.6,3.2,8.9), Vector3(3.6,2.95,10.2), 46.0],
	["pass_west", Vector3(17.6,1.9,-13.4), Vector3(15.4,3.0,-17.0), 60.0],
	["pass_east", Vector3(18.6,1.9,-12.6), Vector3(21.0,3.0,-9.4), 60.0],
	["pass_side", Vector3(13.6,2.4,-12.2), Vector3(17.4,2.9,-16.3), 40.0],
	["bay", Vector3(-3.4,2.0,5.4), Vector3(-3.45,0.0,8.6), 60.0],
	["parked", Vector3(-1.2,1.7,6.2), Vector3(-3.5,0.6,8.8), 60.0],
	["parked_side", Vector3(-6.0,1.5,7.2), Vector3(-3.5,0.6,8.8), 55.0],
	["fix2", Vector3(0,1.7,3.4), Vector3(0,19.0,-15.0), 75.0],
	["fix2_east", Vector3(14.75,1.7,-0.5), Vector3(2,20.0,-15.0), 70.0],
	["fix2_tip", Vector3(-8.2,1.7,-3.0), Vector3(-7.0,22.0,-15.5), 50.0],
]
var only: PackedStringArray = []
var lens := Camera3D.new()


func _take(label: String, at: Vector3, target: Vector3, fov: float) -> void:
	if not only.is_empty() and not label in only:
		return
	lens.transform = Transform3D(Basis.looking_at(at.direction_to(target)), at)
	lens.fov = fov
	for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	await _wait(0.2)
	lens.make_current()
	await _shot(label, true)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	room = load("res://game/campaign/venue_identity.gd").FINAL
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_unpause()
	lens.near = 0.05
	lens.far = 260.0
	lens.cull_mask &= ~PaperView.PAPER_LAYER
	game.room.add_child(lens)
	for view: Array in VIEWS:
		await _take(view[0], view[1], view[2], view[3])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()
