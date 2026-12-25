extends "res://verify/focused/room_gallery.gd"
## Pictures of the Sunrise Ballroom's hour. Run with gpu_run.py.
##   --scene=arrival   the first seconds after the door from After Hours
##   --scene=hours     floor cleaned and portraits hung, step by step
##   --scene=hang      one portrait's change after another, as frames
##   --scene=finale    the third portrait, twice a second
##   --scene=dig       the vacuum in the tall pile
##   --scene=blade     the goal line for the first new skill, and its cut
##   --scene=close     curtains, holdback, plate, organ and chandelier up close
## Options of room_gallery.gd, plus --still for reduced motion.
var scene := "arrival"
var still := false
var frozen := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="): scene = a.trim_prefix("--scene=")
		elif a == "--still": still = true
	room = 2
	super()


func _prepare():
	var j = super()
	j.previous = 1
	if still:
		j.hotel.settings["reduce_motion"] = true
	return j


## A second window takes the focus, and the game pauses itself. Play on.
func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if frozen:
			game.playing = false
		else:
			_unpause()
		await process_frame


func _stand(x: float, z: float, yaw: float, pitch := -0.06, y := 1.64) -> void:
	game.eye.position = Vector3(x, y, z)
	game.eye.rotation = Vector3(pitch, deg_to_rad(yaw), 0)


func _press(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = root.size * 0.5
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Take paper away from the door side first, as a player does.
func _clean(share: float) -> void:
	var order: Array[Vector2] = []
	for c in game.field.cell_count:
		if game.field.remaining[c]:
			var p: Vector2 = game.field.centers[c]
			order.append(Vector2(10.0 - p.y + 0.8 * sin(p.x * 1.7), c))
	order.sort()
	var left: int = roundi(game.field.total * (1.0 - share))
	var cells := PackedInt32Array()
	for item in order:
		if game.field.live_count <= left:
			break
		var c := int(item.y)
		game.field.live_count -= game.field.remaining[c]
		game.field.remaining[c] = 0
		cells.append(c)
	game.view.arrive(cells)


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while not game.ready_to_save or not game.playing:
		await process_frame
	var show = game.hunt.ballroom
	match scene:
		"arrival":
			for i in 7:
				await _shot("arrive%d" % i)
				await _wait(1.1)
			_stand(0, 7, 180, -0.05)
			await _wait(0.2)
			await _shot("arrive_back")
		"hours":
			show.morning.arrived = 1.0
			for step: Array in [[0.0, 0], [0.3, 1], [0.62, 3], [0.94, 7]]:
				if step[0] > 0.0:
					_clean(step[0])
				show.settle(step[1])
				show.morning.arrived = 1.0
				for at: Array in [["door", -8.0, 8.6, -8.0], ["mid", 3.0, 4.0, 30.0], ["south", 2.0, -6.0, 172.0], ["gallery", 16.25, 0.0, 90.0]]:
					_stand(at[1], at[2], at[3])
					_unpause()
					await _wait(0.25)
					await _shot("hour%d_%s" % [roundi(step[0] * 100), at[0]])
		"hang":
			show.morning.arrived = 1.0
			_clean(0.5)
			for id in 3:
				_stand(16.25, (id - 1) * 6.55, -90, 0.0)
				await _wait(0.3)
				await _shot("hang%d_wall" % id)
				game.hunt.found |= 1 << id
				game.hunt.placed |= 1 << id
				game.gallery.restore(game.hunt.placed)
				game.hunt._seat(id)
				show.hang(id)
				game.hunt.placement.emit(id)
				await _wait(0.9)
				await _shot("hang%d_hung" % id)
				_stand(9.0, 6.0, 62, 0.06)
				for i in 5:
					await _wait(1.0)
					_unpause()
					await _shot("hang%d_%d" % [id, i])
		"finale":
			show.morning.arrived = 1.0
			_clean(0.45)
			show.settle(3)
			_stand(3.0, -1.0, 50, 0.02)
			await _wait(0.6)
			await _shot("finale_before")
			game.hunt.found = 7
			game.hunt.placed = 7
			show.hang(2)
			for i in 14:
				await _wait(0.45)
				_unpause()
				await _shot("finale%02d" % i)
		"dig":
			# Bury the nozzle in the tall pile, the way a player meets it.
			show.morning.arrived = 1.0
			journey.kit.levels["motor"] = 3
			_stand(-4.6, 8.9, 0, -0.30)
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			for i in 9:
				_press(i < 6)
				await _wait(0.5)
				_unpause()
				await _shot("dig%d" % i)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		"blade":
			show.morning.arrived = 1.0
			journey.kit.levels["motor"] = 4
			journey.kit.levels["solar_guillotine"] = 0
			journey.kit.buy("solar_guillotine")
			journey.kit.equip_skill(0, "solar_guillotine")
			_stand(-8.4, 8.8, -8.0)
			await _wait(1.0)
			await _shot("blade_goal")
			_stand(-4.6, 8.9, 0, -0.30)
			await _wait(0.6)
			var key := InputEventKey.new()
			key.keycode = journey.kit.belt.key_for("solar_guillotine")
			key.physical_keycode = key.keycode
			key.pressed = true
			var before: int = game.field.live_count
			Input.parse_input_event(key)
			for i in 8:
				await _shot("blade%d" % i)
				await _wait(0.25)
			print("BLADE took ", before - game.field.live_count)
			_stand(-7.6, 7.4, -48, -0.2)
			await _wait(0.8)
			await _shot("blade_after")
		"close":
			show.morning.arrived = 1.0
			for mask in [0, 7]:
				show.settle(mask)
				show.morning.arrived = 1.0
				for at: Array in [["north", 9.2, -6.8, -8.0, 0.15, 2.2], ["west", -9.0, 1.8, 90.0, 0.12, 2.2], ["fold", -11.4, 3.4, 60.0, -0.05, 2.1],
						["fold2", -11.4, 0.2, 120.0, -0.05, 2.1], ["organ", -3.7, -7.2, 0.0, 0.16, 1.9], ["lamp", 2.6, 2.6, 45.0, 0.95, 1.64],
						["label", 17.0, 0.0, -90.0, 0.0, 1.64], ["label_a", 17.4, -5.0, -90.0, -0.05, 1.64], ["label_b", 16.6, 2.6, -120.0, -0.05, 1.64]]:
					_stand(at[1], at[2], at[3], at[4], at[5])
					frozen = true
					await _wait(0.15)
					await _shot("close%d_%s" % [mask, at[0]])
					frozen = false
	quit()
