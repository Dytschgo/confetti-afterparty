extends "res://verify/focused/room_change.gd"
## Goes from the cleaned Aurora through its north door into the Works, with a
## real campaign, and measures every frame until the player can walk:
##   python scripts/gpu_run.py --seconds 50 -- --script res://verify/focused/works_open_bench.gd --
##     --room=7 --save-dir=<new> --out=<dir> [--ahead] [--cast=typhoon_drones:1,...]
## --bare starts from an empty scene: no hall, nothing read, no skill prepared.
## --ahead lets the hall read the files first, as it does near the end of the cleaning.


func _run() -> void:
	journey = _prepare()
	var total: int = journey.TOTALS[7]
	var field = load("res://game/scale/field.gd").new()
	field.setup(total, 5354, {}, true, true)
	field.remaining.fill(0)
	field.live_count = 0
	journey.tour.removed = total - 1
	journey.tour.collect(1)
	journey.checkpoint(field.snapshot())
	for i in mini(3, casts.size()):
		journey.kit.equip_skill(i, casts[i].get_slice(":", 0))
	set_meta("journey_session", journey)
	set_meta("room_card", true)
	Card._ahead_room = Card.WORKS # Holds the reader back until it is measured.
	var bare := "--bare" in OS.get_cmdline_user_args()
	game = Node3D.new() if bare else load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(3.0)
	if not bare:
		_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(1.0)
	var worst := 0.0
	Card._ahead_room = -1
	if not "--ahead" in OS.get_cmdline_user_args():
		Card._ahead_room = Card.WORKS
	if "--ahead" in OS.get_cmdline_user_args():
		times.clear()
		var start := Time.get_ticks_usec()
		await _wait(0.1)
		if Card._ahead_room != Card.WORKS:
			print("AHEAD the hall did not start reading")
		while not Card._ahead.is_empty() or not Card._reading.is_empty():
			var reading: String = Card._reading
			await process_frame
			if times[-1] > 25.0:
				print("HITCH %.0f ms at %s, then %s" % [times[-1], reading.get_file(), Card._reading.get_file()])
		worst = times.max() if not times.is_empty() else 0.0
		var over := times.filter(func(ms): return ms > 25.0)
		print("AHEAD ms=%.0f frames=%d over25=%s" % [(Time.get_ticks_usec() - start) / 1000.0, times.size(), over.map(func(ms): return roundi(ms))])
	print("DOOR equipped=%s bare=%s read_ahead_worst=%.0f" % [journey.kit.belt.equipped_ids(), bare, worst])
	if Card._ahead_room == Card.WORKS and not "--ahead" in OS.get_cmdline_user_args():
		Card._ahead_room = -1
		if not bare:
			game.link.set_process(false)
	Card.marks.clear()
	times.clear()
	var from := Time.get_ticks_usec()
	if bare:
		set_meta("factory_launch", {"mode": "valley", "confetti": 0, "save_dir": journey.profile.root, "journey": journey, "campaign_return": true})
		Card.go(self, Card.FACTORY, Card.WORKS)
	else:
		game._enter_confetti_works()
	while (current_scene == game or not _ready_to_walk()) and Time.get_ticks_usec() - from < 20000000:
		await process_frame
	var open := (Time.get_ticks_usec() - from) / 1000.0
	var parts := PackedStringArray()
	var at := from
	for entry in Card.marks:
		if entry[1] - at > 4000:
			parts.append("%s %.0f" % [entry[0], (entry[1] - at) / 1000.0])
		at = entry[1]
	var slow := []
	var clock := float(from)
	for ms in times:
		clock += ms * 1000.0
		if ms > 50:
			var last := ""
			for entry in Card.marks:
				if entry[1] <= clock:
					last = entry[0]
			slow.append("%.0f(before %s)" % [ms, last])
	print("OPEN ms=%.0f frames=%d worst=%.0f over50=%s" % [open, times.size(), times.max(), " ".join(slow)])
	print("PARTS ", ", ".join(parts))
	quit()
