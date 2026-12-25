extends "res://verify/focused/works_open_bench.gd"
## Reads the files of the Works beside the cleaned Aurora one by one, like the
## hall does, and names those that hold up a picture.


func _run() -> void:
	set_meta("room_card", true)
	journey = _prepare()
	Card._ahead_room = Card.WORKS
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(3.0)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(1.0)
	times.clear()
	await _wait(0.5)
	print("IDLE worst=%.0f" % times.max())
	var kept := []
	var cached := 0
	for path: String in Card.Assets.LIST[Card.WORKS] + [Card.FACTORY]:
		var at := Time.get_ticks_usec()
		if ResourceLoader.has_cached(path):
			kept.append(load(path))
			cached += 1
			if Time.get_ticks_usec() - at > 4000:
				print("CACHED %s %.0f ms" % [path, (Time.get_ticks_usec() - at) / 1000.0])
			continue
		ResourceLoader.load_threaded_request(path)
		var ask := (Time.get_ticks_usec() - at) / 1000.0
		times.clear()
		await process_frame
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
		at = Time.get_ticks_usec()
		kept.append(ResourceLoader.load_threaded_get(path))
		var take := (Time.get_ticks_usec() - at) / 1000.0
		if ask > 8.0 or take > 8.0 or times.max() > 25.0:
			print("FILE %s ask=%.0f take=%.0f frame=%.0f" % [path, ask, take, times.max()])
	print("READ cached=%d all=%d" % [cached, kept.size()])
	quit()
