extends "res://verify/focused/room_gallery.gd"
## Fixed views of The Velvet Limited, the side carriage behind the Midnight
## Express sign: the mail car, then the saloon once the partition is open.
## Paper and HUD are hidden, except in the "paper" view. Options of
## room_gallery.gd, plus --only=<label>,... for part of the set.
##   python scripts/gpu_run.py -- --resolution 1600x900 \
##     --script res://verify/focused/velvet_closeups.gd -- --save-dir=<empty dir> --out=<dir>
## label, eye, target, field of view, in carriage metres.
const MAIL := [
	["49", Vector3(-1.35,1.62,-1.1), Vector3(-0.35,1.12,-6.0), 77.0],
	["49_arrive", Vector3(0,1.64,0), Vector3(0,1.4,-8), 77.0],
	["49_shelf", Vector3(-1.3,1.6,-4.3), Vector3(-3.0,0.95,-5.6), 60.0],
	["49_trolley", Vector3(1.75,1.55,-2.0), Vector3(0,0.95,-4.4), 55.0],
	["49_trolley_side", Vector3(2.35,1.64,-4.9), Vector3(0,0.95,-4.75), 77.0],
	["49_back", Vector3(-1.2,1.64,-9.3), Vector3(0.6,1.2,-3.0), 77.0],
	["49_door", Vector3(0,1.64,-7.6), Vector3(0,1.45,-10.5), 70.0],
	["49_exit", Vector3(0.7,1.64,-2.6), Vector3(0,1.5,1.3), 70.0],
	["49_up", Vector3(0.0,1.64,-1.8), Vector3(0,3.3,-4.4), 77.0],
]
const SALOON := [
	["9", Vector3(0,1.64,-11.0), Vector3(0,1.34,-18), 77.0],
	["9_sofa", Vector3(-0.7,1.6,-13.0), Vector3(2.9,0.85,-15.0), 60.0],
	["9_lamp", Vector3(1.2,1.5,-12.3), Vector3(2.8,1.05,-13.5), 50.0],
	["9_end", Vector3(0.5,1.64,-15.6), Vector3(0,1.5,-18.9), 70.0],
	["9_corner", Vector3(-1.2,1.64,-16.9), Vector3(3.0,1.2,-18.7), 70.0],
	["9_back", Vector3(0,1.64,-18.3), Vector3(0,1.4,-11), 77.0],
	["9_cam", Vector3(0.35,1.3,-16.2), Vector3(0,1.0,-17.2), 45.0],
	["9_window", Vector3(0.2,1.64,-15.0), Vector3(3.3,1.75,-15.0), 77.0],
	["9_portal", Vector3(0,1.64,-7.9), Vector3(0,1.5,-13), 70.0],
]
var only: PackedStringArray = []
var lens := Camera3D.new()


func _take(views: Array) -> void:
	for view: Array in views:
		if not only.is_empty() and not view[0] in only:
			continue
		lens.position = view[1]
		lens.look_at(game.service.to_global(view[2]))
		lens.fov = view[3]
		lens.make_current()
		for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
			layer.hide()
		await _wait(0.15)
		await _shot(view[0], true)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	room = 10
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_unpause()
	game.service_beacon.hide()
	var started := Time.get_ticks_usec()
	game.service.enter(game.eye, low)
	print("VELVET built in %.1f ms" % ((Time.get_ticks_usec()-started)/1000.0))
	game.mount.hide()
	game.service.add_child(lens)
	lens.near = 0.05
	lens.far = game.eye.far
	await _wait(0.4)
	await _take(MAIL)
	game.service._open()
	game.service.space._ratchet = 1.0
	await _take(SALOON)
	if only.is_empty() or "9_prize" in only:
		for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
			layer.show()
		game.service.claimed = true
		game._inspect_service(true)
		await _wait(1.0)
		await _shot("9_prize", true)
	quit()
