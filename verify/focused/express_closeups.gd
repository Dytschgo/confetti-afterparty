extends "res://verify/focused/room_gallery.gd"
## Fixed close views of the Midnight Express exhibits, its valley and the two
## games with models of their own. Paper and HUD are hidden. Same options as
## room_gallery.gd, plus --only=<label>,... to take part of the set.
##   python scripts/gpu_run.py -- --script res://verify/focused/express_closeups.gd -- \
##     --save-dir=<empty dir> --out=<dir>
const PaperView = preload("res://game/scale/view.gd")
const SummitTrial = preload("res://game/scale/activities/express/trials.gd")
## label, eye, target, field of view, in hall metres.
const HALL := [
	["3", Vector3(25.7,1.95,9.7), Vector3(27,0.72,12.2), 52.0],
	["3_front", Vector3(27,1.64,10.05), Vector3(27,0.95,12.2), 62.0],
	["3_side", Vector3(29.4,1.7,11.4), Vector3(27,0.75,12.5), 55.0],
	["4", Vector3(13.9,1.75,1.9), Vector3(18.1,1.55,-0.5), 55.0],
	["4_back", Vector3(22.7,1.75,2.4), Vector3(18.6,1.6,-0.6), 58.0],
	["4_roof", Vector3(12.9,4.6,2.9), Vector3(18.3,2.2,-0.5), 50.0],
	["5", Vector3(28.9,1.62,8.9), Vector3(30.55,1.35,9.35), 45.0],
	["36", Vector3(15.5,1.8,0.25), Vector3(17.75,1.15,-0.5), 50.0],
	["37", Vector3(5.3,5.5,5.6), Vector3(7.7,7.95,3.0), 42.0],
	["37_hall", Vector3(1.2,1.64,7.6), Vector3(0.2,6.4,-6), 70.0],
	["38", Vector3(26.0,1.75,14.6), Vector3(27.4,3.1,18.2), 66.0],
	["38_wide", Vector3(24.4,1.9,10.4), Vector3(27.3,3.0,18.2), 66.0],
	["39", Vector3(28.6,2.0,8.6), Vector3(36.0,1.2,5.0), 48.0],
	["40", Vector3(29.9,2.0,10.0), Vector3(43.0,1.0,12.0), 46.0],
	["40_south", Vector3(24.5,2.0,14.0), Vector3(20.0,0.0,40.0), 55.0],
	["fix1", Vector3(15.2,1.7,0.9), Vector3(17.0,2.5,-0.5), 74.0],
	["fix1_summit", Vector3(24.6,1.7,8.5), Vector3(27,1.7,12), 60.0],
]
var only: PackedStringArray = []
var lens := Camera3D.new()


func _take(label: String, host: Node3D, at: Vector3, target: Vector3, fov: float, near := 0.05) -> void:
	if not only.is_empty() and not label in only:
		return
	if lens.get_parent():
		lens.get_parent().remove_child(lens)
	host.add_child(lens)
	lens.transform = Transform3D(Basis.looking_at(at.direction_to(target)), at)
	lens.fov = fov
	lens.near = near
	lens.far = 260.0
	lens.cull_mask &= ~PaperView.PAPER_LAYER
	lens.make_current()
	for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	await _wait(0.2)
	lens.make_current()
	await _shot(label, true)


func _wants(labels: Array) -> bool:
	for label: String in labels:
		if only.is_empty() or label in only:
			return true
	return false


func _open(site: int) -> bool:
	var arcade = game.arcade
	_unpause()
	arcade._mask = (1 << site) - 1
	var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
	game.eye.make_current()
	game.eye.position = Vector3(stand.x, game.eye.position.y, stand.y)
	game.eye.look_at(arcade._floor.targets[site])
	await _wait(0.3)
	arcade.try_enter()
	var limit := Time.get_ticks_msec() + 9000
	while arcade._opening != 0 and Time.get_ticks_msec() < limit:
		await process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not arcade._attempt:
		print("CLOSEUPS site %d did not open: here=%d %s" % [site, arcade._here(), game.notice])
	return arcade._attempt != null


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
	for view: Array in HALL:
		await _take(view[0], game.room, view[1], view[2], view[3])
	if _wants(["fix1_game"]) and await _open(0):
		await _take("fix1_game", game.arcade._attempt._view, game.arcade._attempt._view.camera.position,
			game.arcade._attempt._view.camera.position-game.arcade._attempt._view.camera.basis.z,
			game.arcade._attempt._view.camera.fov)
		lens.get_parent().remove_child(lens)
		game.arcade.leave()
		await _wait(0.4)
	if _wants(["41","41_drive","41_side","41_win","42","42_trolley","43"]) and await _open(2):
		await _summit(game.arcade._attempt)
	quit()


func _summit(attempt) -> void:
	var view = attempt._view
	var stage = view._summit
	var lift: float = stage.position.y
	var trial = attempt.game
	var up := Vector3.UP*lift
	# The driver's view of the luggage rack, then the bay as the train arrives.
	await _take("43", view, up+Vector3(0.12,2.2,1.05), up+Vector3(0.669,1.62,-0.148), 34.0, 0.02)
	trial.cart_s = 196.0
	attempt.advance(0.0)
	var bay := SummitTrial.road_center_x(212.0)
	await _take("41_drive", view, up+Vector3(bay,2.17,-194.4), up+Vector3(bay+2,1.0,-207), 61.0, 0.02)
	await _take("41", view, up+Vector3(bay-2.5,5.2,-193.0), up+Vector3(bay+10.6,2.9,-210.0), 46.0, 0.02)
	await _take("41_side", view, up+Vector3(bay-6,4.0,-209.0), up+Vector3(bay+10,2.6,-212.5), 52.0, 0.02)
	await _take("42", view, up+Vector3(bay,3.4,-207.0), up+Vector3(bay,1.0,-225.0), 40.0, 0.02)
	trial.cart_s = 214.0
	trial.suitcase_unload = 1.0
	attempt.advance(0.0)
	await _take("42_trolley", view, up+Vector3(bay+3.4,2.5,-207.0), up+Vector3(bay+7.4,0.9,-212.0), 44.0, 0.02)
	# Same framing as the camera cut on delivery.
	var eye := Vector3(-5.1,4.3,-214.0-9.3)
	var ahead: Vector3 = eye.direction_to(stage._collector.position+Vector3.UP*1.4)+eye.direction_to(stage._trolley_top+Vector3.UP*0.6)
	await _take("41_win", view, up+eye, up+eye+ahead, 61.0, 0.02)
