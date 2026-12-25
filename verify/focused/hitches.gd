extends "res://verify/focused/speed_audit.gd"
## Every long frame on the player's own way: through the door into --room behind
## the card, look round, vacuum, save, open Supplies, look at each skill, walk on.
## Options of room_gallery.gd, plus --from=<room before> and --over=<ms>.
const Card = preload("res://ui/room_card.gd")
var part := "door"
var over := 25.0
var worst := {}
var clock := 0
var counting := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--over="): over = float(a.get_slice("=", 1))
	super()
	process_frame.connect(_watch)


func _watch() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now-clock)/1000.0
	var from := clock
	clock = now
	if not counting:
		return
	worst[part] = maxf(worst.get(part, 0.0), ms)
	if ms <= over:
		return
	var inside := PackedStringArray()
	var last_mark := ""
	if part == "door":
		for entry in Card.marks:
			if entry[1] <= from: last_mark = entry[0]
			elif entry[1] <= now: inside.append(entry[0])
	print("HITCH room=%d %s %.0f ms script=%.0f draw=%.0f rest=%.0f pipelines=%s after=%s in=%s" % [room, part, ms,
		maxf(0.0, (drawn_from-from)/1000.0), maxf(0.0, (drawn_to-maxi(drawn_from,from))/1000.0), (now-drawn_to)/1000.0,
		_pipelines(), last_mark, "+".join(inside)])


func _run() -> void:
	var to := room
	var from := 0 # From the Lobby every hall is open.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="): from = int(a.get_slice("=", 1))
	room = from
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://main.tscn" if room < 2 else "res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(2.0)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(0.5)
	set_meta("room_card", true)
	Card.marks.clear()
	room = to
	counting = true
	var began := Time.get_ticks_msec()
	if from < 2:
		game._travel(to)
	else:
		game.link.travel(to)
	await process_frame
	while Card.live or current_scene == null or current_scene == game or not current_scene.is_inside_tree() or not current_scene.get("playing"):
		await process_frame
		if Time.get_ticks_msec()-began > 25000:
			print("HITCH room=%d never opened" % room)
			quit(1)
			return
	game = current_scene
	print("HITCH room=%d opened after %d ms" % [room, Time.get_ticks_msec()-began])
	await _next("settle", 0.6)
	part = "turn"
	for i in 40:
		_look(75, 30.0*sin(i*0.5))
		await _wait(0.03)
	_look(0, 90)
	part = "first pull"
	_press(true)
	for i in 30:
		_look(9, 0)
		await _wait(0.05)
	part = "vacuum"
	for i in 60:
		_look(14, 0)
		await _wait(0.05)
		journey.kit.count = 0
	_press(false)
	await _next("rest", 0.3)
	part = "save"
	game.dirty = true
	game._save_during_play()
	await _wait(0.8)
	part = "supplies"
	_key(KEY_B)
	await _wait(0.6)
	if game.pages.shop and game.pages.shop.is_visible_in_tree():
		game.pages.shop._switch(true)
		for id: String in game.pages.shop._visible_ids():
			part = "skill "+id
			game.pages.shop._rows[id].grab_focus()
			await _wait(0.8)
	else:
		print("HITCH room=%d Supplies did not open" % room)
	part = "close"
	_key(KEY_ESCAPE)
	await _wait(0.5)
	counting = false
	var line := PackedStringArray()
	for name in worst:
		line.append("%s %.0f" % [name, worst[name]])
	print("HITCH room=%d WORST %s" % [room, ", ".join(line)])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()


func _next(name: String, seconds: float) -> void:
	part = name
	await _wait(seconds)
