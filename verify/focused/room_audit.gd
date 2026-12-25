extends "res://verify/focused/room_gallery.gd"
## One room, measured and photographed for a review: time to load, frame times
## while turning on the spot and while vacuuming forward. Options of
## room_gallery.gd. Run with gpu_run.py --exclusive and any --resolution.
## --settle first waits for the shop, which the game builds behind the title or the
## loading card; this tool has neither, so its first second belongs to the shop.


func _line(label: String) -> void:
	var s := times.duplicate()
	s.sort()
	var slow := 0
	for ms: float in s:
		slow += int(ms > 16.7)
	print("AUDIT room=%d part=%s n=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f at=%d over16=%d draws=%d prims=%d vram=%d size=%s" % [room, label, s.size(),
		s[s.size()/2], s[int(s.size()*0.95)], s[int(s.size()*0.99)], s[-1], times.find(s[-1]), slow,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576, root.size])


func _hold(button: bool, down: bool) -> void:
	var e: InputEvent
	if button:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = root.size*0.5
	else:
		e = InputEventKey.new()
		e.keycode = KEY_W
		e.physical_keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	var t0 := Time.get_ticks_msec()
	game = load("res://main.tscn" if room < 2 else "res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	# Playable once ten frames in a row are quick.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var calm := 0
	var worst := 0.0
	while calm < 10:
		await process_frame
		calm = calm+1 if times[-1] < 25.0 else 0
		worst = maxf(worst, times[-1])
	print("AUDIT room=%d part=load ms=%d worst=%.0f" % [room, Time.get_ticks_msec()-t0, worst])
	if "--settle" in OS.get_cmdline_user_args():
		await _wait(4.0)
	_unpause()
	await _shot("start")
	times.clear()
	for i in 60:
		_look(47, 0)
		await _wait(0.05)
	_line("turn")
	for i in 3:
		_look(700, 0)
		await _wait(0.3)
		await _shot("turn%d" % (i+1))
	_look(700, 90)
	await _wait(0.2)
	times.clear()
	_hold(true, true)
	_hold(false, true)
	await _wait(4.0)
	_line("work")
	await _shot("work")
	_hold(false, false)
	_hold(true, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()
