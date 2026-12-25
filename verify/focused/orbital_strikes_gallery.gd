extends "res://verify/focused/room_gallery.gd"
## Both strikes of the Orbital Pavilion from fixed cameras, with the real
## renderer. Options of room_gallery.gd, plus --part=arrive|one|two|clear|close|time, and --still for reduced motion.
##   python scripts/gpu_run.py --seconds 60 -- --resolution 1720x720 \
##     --script res://verify/focused/orbital_strikes_gallery.gd -- --save-dir=<empty> --out=<dir> --room=6 --part=one
var part := "arrive"


func _clean_to(share_left: float) -> void:
	var f = game.field
	var n: int = f.gather(game.eye.position, maxi(0, f.floor_left()-int(f.total*share_left)))
	game.tour.removed += n
	game.view.apply_pull()
	game.view._flights.clear()
	game.orbital_clock.refresh(f)
	journey.commit_main_pickup()


func _view(label: String, at: Vector3, to: Vector3, measure := false) -> void:
	game.eye.position = at
	game.eye.look_at(to)
	await _wait(0.12)
	await _shot(label, measure)


# Skip to a moment of the running strike, in seconds after the first landing.
func _moment(seconds: float) -> void:
	var d = game.deliveries
	while d.active() and d.clock < seconds:
		_unpause()
		await process_frame


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.trim_prefix("--part=")
	journey = _prepare()
	journey.previous = 8
	if "--still" in OS.get_cmdline_user_args():
		journey.hotel.settings["reduce_motion"] = true
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.5)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var f = game.field
	match part:
		"arrive":
			print("ARRIVE ",game.eye.position," door ",game.doors.forward.global_position)
			await _shot("a0_start")
			await _view("a1_ahead", Vector3(0,1.9,8), Vector3(0.6,3.2,-10))
			await _view("a2_above", Vector3(0,17,9), Vector3(0,0,-1))
			await _view("a3_east", Vector3(9.2,2.2,4), Vector3(24,2,-7))
			await _view("a4_west", Vector3(-9.2,2.6,0), Vector3(-24,2,-1))
			await _view("a5_back", Vector3(0,2.0,-8), Vector3(0,1.4,9))
		"one", "two":
			var wave := 0 if part == "one" else 1
			if wave:
				f.land_all()
				f.released = 0
				f._hold_back(Vector2(-3,2.1))
				# As after the first strike: its paper gone, the second still up.
				f.release_wave()
				f.land(2.0)
				game.deliveries.show_node._landed = [true, true, false, false] as Array[bool]
				game.deliveries.show_node._done = [true, true, false, false] as Array[bool]
				game.deliveries.show_node.finish(0)
				game.view.arrive(f._landing)
			_clean_to(f.recipe.trigger(wave)*0.99)
			game.eye.position = Vector3(0,1.7,8)
			await _wait(0.4)
			for shot: Array in [[-3.0,0,"warn"],[0.4,0,"first"],[2.5,0,"fall"],[4.0,1,"over"],[6.0,2,"up"],[7.5,3,"walk"],
					[11.5,0,"next"],[14.0,1,"nextover"],[16.0,4,"side"],[18.5,5,"pier"]]:
				await _moment(shot[0])
				var v: Array = [[Vector3(0,1.7,8),Vector3(0,2.6,-6)],[Vector3(0,17,10),Vector3(0,0,-1)],
					[Vector3(0,1.7,7),Vector3(0,14,-6)],[Vector3(-4.6,1.8,4.4),Vector3(3,1.6,-3)],
					[Vector3(9.4,2.2,4.6),Vector3(-4,2,-4)],[Vector3(-14.5,2.0,-1),Vector3(-26,2.4,-2)]][shot[1]]
				await _view("%s_%s" % [part, shot[2]], v[0], v[1])
			while game.deliveries.active():
				_unpause()
				await process_frame
			await _view(part+"_landed", Vector3(0,17,10), Vector3(0,0,-1))
			await _view(part+"_landed_eye", Vector3(0,1.7,8), Vector3(0,2.6,-6))
		"close":
			f.land_all()
			game.deliveries.show_node.finish(1)
			_clean_to(0.0)
			game.playing = false
			var hall = game.orbital_clock.dial
			hall.running = true
			hall.progress = 0.42
			hall.post = 8.0/12.0
			for i in 60:
				hall.tick(0.1)
			game.hud.hide()
			game.pages.hide()
			for v: Array in [["dial",Vector3(4.2,1.7,-7),Vector3(4.34,5.0,-13)],["dial_left",Vector3(-2.6,1.7,-6.5),Vector3(4.34,5.0,-13)],
					["dial_right",Vector3(10.5,1.7,-6.5),Vector3(4.34,5.0,-13)],["dial_near",Vector3(5.6,4.6,-9.2),Vector3(5.6,6.2,-13)],
					["floor",Vector3(0,1.7,3.2),Vector3(0,0,0)],["floor_left",Vector3(-2.4,1.0,1.0),Vector3(0,0,0)],
					["floor_near",Vector3(0.9,0.7,1.2),Vector3(0.2,0,-0.2)],["floor_top",Vector3(0,5,0.3),Vector3(0,0,0)],
					["court",Vector3(0,17,10),Vector3(0,0,-1)],["wells",Vector3(-2.6,3.6,6.4),Vector3(-6.4,0,1.6)],
					["clean",Vector3(0,1.7,8),Vector3(0.6,3.2,-10)]]:
				await _view("c_"+v[0], v[1], v[2])
		"clear":
			await get_clear()
		"time":
			# The big clean-up is this script's own hitch: let it pass first.
			_clean_to(f.recipe.trigger(0)+0.003)
			game.eye.position = Vector3(0,1.7,8)
			_unpause()
			await _wait(2.0)
			_clean_to(f.recipe.trigger(0)-0.0005)
			times.clear()
			var slow := []
			while not game.deliveries.active():
				_unpause()
				await process_frame
			while game.deliveries.active():
				_unpause()
				await process_frame
				if times.size() and times[-1] > 25.0:
					slow.append("%.1f ms at %.2f s" % [times[-1],game.deliveries.clock])
				if game.deliveries.clock > 12.0:
					break
			print("STRIKE slow ",slow)
			var s := times.duplicate()
			s.sort()
			print("STRIKE frames=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f size=%s" % [s.size(),s[s.size()/2],s[int(s.size()*0.95)],s[int(s.size()*0.99)],s[-1],root.size])
	quit()


func get_clear() -> void:
	var f = game.field
	f.release_wave()
	f.land(2.0)
	game.view.arrive(f._landing)
	game.deliveries.show_node.finish(0)
	var node = game.deliveries.show_node
	for c in node._cells[0]:
		var n: int = f.remaining[c]
		f.remaining[c] = 0
		f.live_count -= n
		game.tour.removed += n
	f.pulse += 2
	game.view.apply_pull()
	await _view("clear_goal", Vector3(0,1.7,8), Vector3(0,1.0,-2))
	print("CLEAR playing=%s ring=%s" % [game.playing, node._done])
	await _play(0.8)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = root.size*0.5
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	for i in 4:
		_unpause()
		await _view("clear_%d" % i, Vector3(0,1.7,6.5-i*0.4), Vector3(0,0.8,-2))
		await _play(0.5)
		print("CLEAR playing=%s ring=%s bag=%d gravity=%.1f" % [game.playing, node._done, game.tour.bin, node._gravity])
	down.pressed = false
	Input.parse_input_event(down)


# Another window may take the focus, which pauses the game. Keep it running.
func _play(seconds: float) -> void:
	var until := Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec() < until:
		_unpause()
		await process_frame
