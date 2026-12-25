extends "res://verify/focused/room_gallery.gd"
## Goes through the door from --room to --to (default: the next in the route)
## and measures every frame until the player can walk. Run with
## gpu_run.py --exclusive; --shots photographs the change as well.
const Card = preload("res://ui/room_card.gd")
var to := 0


func _arg(id: String, fallback: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % id):
			return int(a.get_slice("=", 1))
	return fallback


func _ready_to_walk() -> bool:
	return current_scene != null and is_instance_valid(current_scene) and (current_scene != game or (to < 2 and room < 2)) \
		and current_scene.is_inside_tree() and (current_scene.get("playing") == true or current_scene.get("mode") == "play" or current_scene.has_method("_start_valley")) and Card.live == null


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://main.tscn" if room < 2 else "res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(3.0)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(0.5)
	to = _arg("to", room + 1)
	Card.marks.clear()
	set_meta("room_card", true)
	times.clear()
	var from := Time.get_ticks_usec()
	if to == 11: # The Works, through the menu that offers them.
		set_meta("factory_launch", {"mode": "valley", "low": false, "confetti": 0, "save_dir": "", "campaign_return": false})
		Card.go(self, Card.FACTORY, Card.WORKS)
	elif room < 2:
		game._travel(to)
	else:
		game.link.travel(to)
	await process_frame
	var tries := 0
	while not _ready_to_walk():
		tries += 1
		if "--shots" in OS.get_cmdline_user_args() and tries in [25, 60]:
			await _shot("card%d_%d" % [to, tries])
		if tries == 600:
			print("WAITING ", current_scene, " ", game, " ", journey.current, " ", current_scene.get("playing") if current_scene else null)
		await process_frame
	var open := (Time.get_ticks_usec() - from) / 1000.0
	var calm := 0
	while calm < 12:
		await process_frame
		calm = calm + 1 if times[-1] < 30.0 else 0
	var slow := []
	var clock := float(from)
	for i in times.size():
		clock += times[i] * 1000.0
		if times[i] > _arg("over", 60):
			# The steps that were reached inside this frame, or the last before it.
			var inside := PackedStringArray()
			var last := ""
			for entry in Card.marks:
				if entry[1] <= clock - times[i] * 1000.0:
					last = entry[0]
				elif entry[1] <= clock:
					inside.append(entry[0])
			slow.append("%d:%.0f(after %s: %s)" % [i, times[i], last, "+".join(inside)])
	print("CHANGE %d>%d open_ms=%.0f frames=%d worst=%.0f over60=%s" % [room, to, open, times.size(), times.max(), " ".join(slow)])
	var at := from
	var parts := PackedStringArray()
	for entry in Card.marks:
		if entry[1] - at > 8000:
			parts.append("%s %.0f" % [entry[0], (entry[1] - at) / 1000.0])
		at = entry[1]
	print("PARTS %d>%d %s" % [room, to, ", ".join(parts)])
	quit()
