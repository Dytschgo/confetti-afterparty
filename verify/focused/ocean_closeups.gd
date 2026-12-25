extends "res://verify/focused/express_closeups.gd"
## Fixed views of the Ocean Terminal, its liner and what the harbour games
## change on the floor. Paper stays visible with --paper. Same options as
## room_gallery.gd, plus --only=<label>,... to take part of the set.
##   python scripts/gpu_run.py -- --script res://verify/focused/ocean_closeups.gd -- \
##     --save-dir=<empty dir> --out=<dir>
const PYLON := Vector3(12.45,9.84,-9.75)
const VIEWS := [
	["quay", Vector3(9.5,1.64,-19.5), Vector3(36,5,-16), 80.0],
	["lookout", Vector3(14.0,1.64,-1.75), Vector3(36,5,-14), 80.0],
	["hall", Vector3(2,1.64,5), Vector3(20,4,-6), 75.0],
	["above", Vector3(30,34,6), Vector3(36.5,2,-16.35), 60.0],
	["side", Vector3(14,9,-40), Vector3(36.5,5,-16.35), 60.0],
	["far", Vector3(60,14,-46), Vector3(36.5,5,-16.35), 60.0],
	["map", Vector3(12,96,-14), Vector3(12,0,-14.01), 62.0],
]


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	room = 4
	journey = _prepare()
	if "--calm" in OS.get_cmdline_user_args():
		journey.hotel.settings["reduce_motion"] = true
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_unpause()
	var full := 0.0
	var gift := -1
	var sail := -1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--full="): full = float(a.trim_prefix("--full="))
		elif a.begins_with("--gift="): gift = int(a.trim_prefix("--gift="))
		elif a.begins_with("--sail="): sail = float(a.trim_prefix("--sail="))
	if full > 0.0:
		_sweep(full)
	if "--time" in OS.get_cmdline_user_args():
		await _time()
		quit()
		return
	if gift >= 0:
		game.arcade._mask |= 1 << gift
		await _gift(gift)
	elif sail >= 0.0:
		await _voyage(sail)
	else:
		if full > 0.0:
			for i in 24 if full < 0.9 else 60:
				_unpause()
				await _wait(0.5)
		for view: Array in VIEWS:
			await _take(view[0], game.room, view[1], view[2], view[3])
		# The pylon, the ropeway and the bales on the after deck, three sides each.
		var ship: Transform3D = game.sailing._ship.global_transform
		var deck: Vector3 = ship*Vector3(15.0,9.0,0)
		for i in 3:
			await _take("deck_%d" % i, game.room, deck+Vector3(9,5,0).rotated(Vector3.UP,TAU*i/3.0+0.5), deck, 55.0)
			await _take("pylon_%d" % i, game.room, PYLON+Vector3(7,3,0).rotated(Vector3.UP,TAU*i/3.0+0.5), PYLON+Vector3.UP*1.5, 55.0)
	quit()


## Clears this part of the floor at once, evenly over the hall.
func _sweep(part: float) -> void:
	var field = game.field
	var cells := PackedInt32Array()
	for c in field.cell_count:
		if posmod(c*7919,1000) < int(part*1000.0):
			cells.append(c)
	game.tour.load_aboard(field.lift(cells))
	game.view.arrive(cells)


func _gift(site: int) -> void:
	var stand: Vector2 = game.arcade._floor.landmarks["site_%d" % site]
	game.eye.position = Vector3(stand.x, game.eye.position.y, stand.y)
	game.eye.look_at([Vector3(-5.35,1.2,-1.45), Vector3(-5,1.6,-19), Vector3(9.0,0.6,-25)][site])
	for i in 8:
		_unpause()
		await _wait(0.8)
		await _shot("gift%d_%d" % [site, i], true)


## Clears the floor and follows the liner from the quay for some seconds.
func _voyage(seconds: float) -> void:
	_sweep(1.0)
	game.eye.position = Vector3(9.5, 1.64, -19.5)
	var clock := 0.0
	var n := 0
	while clock < seconds:
		var at: Vector3 = game.sailing._ship.global_position+Vector3.UP*6.0
		game.eye.look_at(at)
		_unpause()
		await _wait(2.4)
		clock += 2.4
		await _shot("sail_%02d" % n, true)
		n += 1


## Frame times without pictures: the floor, each gift, then the departure.
func _time() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(1.5)
	for part in ["floor", "gift0", "gift1", "gift2", "sail"]:
		_unpause()
		if part == "sail":
			game.arcade._mask = 7
			_sweep(1.0)
			await _wait(0.3)
			game.eye.position = Vector3(9.5, 1.64, -19.5)
			game.eye.look_at(Vector3(30, 5, -25))
		elif part != "floor":
			game.arcade._mask |= 1 << int(part.right(1))
		times.clear()
		await _wait(20.0 if part == "sail" else 7.0 if part != "floor" else 3.0)
		var s := times.duplicate()
		s.sort()
		var slow := []
		var clock := 0.0
		for ms in times:
			clock += ms
			if ms > 30.0:
				slow.append("%.0f ms at %.1f s" % [ms,clock/1000.0])
		print("SLOW ", part, " ", slow)
		print("TIME %s n=%d p50=%.2f p95=%.2f max=%.1f" % [part, s.size(), s[s.size()/2], s[int(s.size()*0.95)], s[-1]])
