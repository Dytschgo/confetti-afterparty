extends "res://verify/focused/room_gallery.gd"
## Walks the states of one hall and reads the three places that talk to the
## player: goal line, prompt and message. Fails when one says what another
## already says, or when they send the player to different things.
##   --headless --script res://verify/focused/one_instruction.gd -- --save-dir=<empty dir> --room=5
## With --out=<dir> in a real window (scripts/gpu_run.py) it saves a picture of
## the main states instead: arrival, cabinet, middle, event, prize, end.
const Tests = preload("res://verify/focused/fixture.gd")
const OneTask = preload("res://game/campaign/one_task.gd")
const Tour = preload("res://game/scale/tour.gd")
const Record = preload("res://game/campaign/activity_record.gd")
var t: Tests
var states := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--save-dir="): save = a.trim_prefix("--save-dir=")
		elif a.begins_with("--room="): room = int(a.trim_prefix("--room="))
		elif a.begins_with("--out="): out = a.trim_prefix("--out=")
	t = Tests.new("one-instruction-%d" % room)
	if out:
		DirAccess.make_dir_recursive_absolute(out)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		_unpause()
		await process_frame


## Seconds of play. The hall runs on; nothing is skipped.
func _play(seconds: float) -> void:
	# Pictures wait in real time, so play faster between them.
	Engine.time_scale = 5.0 if out else 1.0
	Engine.max_physics_steps_per_frame = 16
	var until: float = seconds
	while until > 0.0:
		_unpause()
		await physics_frame
		until -= Engine.time_scale / Engine.physics_ticks_per_second
	Engine.time_scale = 1.0


func _read(state: String, photo := "") -> void:
	_unpause()
	await _frames(3)
	states += 1
	var goal: String = game.hud.objective_label.text
	var prompt: String = game.hud._prompt_text
	var news: String = game.notice if game.notice_time > 0.0 else ""
	print("SAYS %s | goal: %s | prompt: %s | message: %s" % [state, goal, prompt, news])
	t.check(not goal.is_empty(), "%s: there is one goal" % state)
	for pair: Array in [["prompt", goal, prompt], ["message", goal, news], ["message and prompt", prompt, news]]:
		# "E  Winter Garden" at that very door is how the goal is done.
		if pair[0] == "prompt" and _offer(prompt):
			continue
		t.check(not OneTask.repeats(pair[1], pair[2]), "%s: the %s says something new: '%s' / '%s'" % [state, pair[0], pair[1], pair[2]])
	t.check(not OneTask.differs(goal, news), "%s: the message leads nowhere else: '%s' / '%s'" % [state, goal, news])
	# A key at the thing in front of the player is an offer. Any other order is a second job.
	if not _offer(prompt):
		t.check(not OneTask.differs(goal, prompt), "%s: the prompt leads nowhere else: '%s' / '%s'" % [state, goal, prompt])
	# The arrow belongs to the goal: one list gives both.
	t.check(goal.begins_with(game.link.goal().left(8)), "%s: the line shows the current goal" % state)
	if out and photo:
		await _wait(0.5)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("room%02d_%s.png" % [room, photo]))


func _offer(text: String) -> bool:
	return RegEx.create_from_string("^[A-Z]\\s{2,}").search(text) != null


func _stand(at: Vector2, face: Vector3) -> void:
	game.eye.position = Vector3(at.x, 1.64 + game.field.footing(at), at.y)
	game.eye.look_at(face)


func _home() -> void:
	_stand(Vector2(0, 5.2), Vector3(0, 1.5, -6))


## Takes paper off the floor in one go and lets the hall notice.
func _clean_to(left: int) -> void:
	var field = game.field
	var n: int = field.floor_left() - left
	if n > 0:
		field.gather(Vector3(0, 1.6, 8), n)
	if left == 0 and field.live_count: # Loads the pictures left out.
		field.land_all()
		field.gather(Vector3(0, 1.6, 8), field.floor_left())
	game.tour.removed = field.total - field.live_count
	game.dirty = true
	field.last_hit = Vector3(0, 0.1, 2)
	game.view.apply_pull(false, false, true)
	game.link.refresh()
	if game.hunt:
		game.hunt.sync()
	game._after_skill_pickup()


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(12)
	if out:
		await _wait(2.0)
	await _read("arrival", "1_arrival")
	t.check(not "Supplies" in game.notice, "no offer covers the arrival")
	await _cabinets("at the start")
	_home()
	await _plates()
	await _full_bag()
	await _middle()
	await _prizes()
	await _end()
	t.check(states >= 6, "%d states read" % states)
	t.finish(self)


## Message, save warning, arrow, caption and prompt each keep their own place.
func _plates() -> void:
	var pages = game.pages
	game._message("Port mail   ·   A longer message that takes two lines on its plate after a big sale")
	pages.failure("Could not save. The room is still open.")
	await _frames(4)
	pages.subtitles._show_line("Narrator", "The gallery is complete. Three suspects, all of them guests, and not one with an alibi.")
	await process_frame
	var notice: Rect2 = game.hud.notice_panel.get_global_rect()
	var warning: Rect2 = pages.error.get_global_rect()
	var caption: Rect2 = pages.subtitles.plate.get_global_rect()
	var strip: Rect2 = game.hud.prompt_panel.get_global_rect()
	t.check(pages.error.is_visible_in_tree() and not warning.intersects(notice) and not warning.intersects(strip) and not warning.intersects(caption),
		"the save warning has a place of its own: %s" % warning)
	t.check(caption.end.x < game.hud.size.x * 0.5 and not caption.intersects(strip), "the caption stays left of the vacuum: %s" % caption)
	for turn in 24:
		pages.arrow.indicate(Vector2.UP.rotated(TAU * turn / 24.0))
		var tip: Vector2 = pages.arrow._tip()
		t.check(not notice.has_point(tip) and not warning.has_point(tip) and not caption.has_point(tip), "the arrow keeps off the plates at %d°" % (turn * 15))
	pages.failure("")
	pages.subtitles.clear()
	game.notice_time = 0.0


func _cabinets(when: String) -> void:
	if not game.arcade:
		return
	for site in 3:
		if game.arcade._mapped():
			_stand(game.arcade._floor.landmarks["site_%d" % site], game.arcade._floor.targets[site])
		else:
			continue
		await _play(0.8)
		await _read("cabinet %d %s" % [site, when], "2_cabinet%d" % site if when == "at the start" else "")
		t.check(game.mount.position.y < -0.3 or game.arcade._here() < 0, "the tool is out of the way of sign %d" % site)
		if game.arcade._locked(site) or game.arcade._needs_seals():
			game.arcade.try_enter()
			await _read("locked cabinet %d after E" % site)
			game.arcade.clear_route()


func _full_bag() -> void:
	var kit = journey.kit
	var had: int = kit.count
	kit.count = kit.capacity()
	await _read("full bag")
	t.check("nload" in game.link.goal() or "arch" in game.link.goal() or game.hunt != null, "a full bag goes to the station")
	kit.count = had


func _middle() -> void:
	var field = game.field
	if not game.deliveries:
		for part: float in [0.7, 0.4, 0.15]:
			_clean_to(int(field.total * part))
			await _play(1.0)
			await _read("%d%% left" % roundi(part * 100), "4_middle" if part == 0.4 else "")
		return
	for wave in mini(field.waves, 1 if out else 9):
		var trigger: float = field.total * field.recipe.trigger(field.released)
		_clean_to(int(trigger * 1.2))
		await _play(0.6)
		await _read("before load %d" % (wave + 1), "3_middle" if wave == 0 else "")
		_clean_to(int(trigger * 0.99))
		await _play(0.4)
		if not game.deliveries.active() and not game.deliveries.show_node.ready_for(wave):
			# The arena's second encore waits for the first light and its pot.
			await _read("the last of load %d" % wave)
			_clean_to(1) # Nothing left would land the next load at once.
			await _play(7.0)
		if not t.check(game.deliveries.active(), "load %d starts" % (wave + 1)):
			return
		var show = game.deliveries.show_node
		await _read("load %d is called" % (wave + 1))
		await _play(show.warning(wave) + show.seconds(wave) * 0.4)
		await _read("load %d comes down" % (wave + 1), "4_event" if wave == 0 else "")
		while game.deliveries.active():
			await _play(1.0)
		await _read("load %d has landed" % (wave + 1))
		await _play(6.0)
		if game.tidal_crossing and game.tidal_crossing.wanted():
			# The next tide waits for the visitor. Take the gift and go on.
			t.check(game.link.goal() == game.tidal_crossing.goal(), "the low tide leads to the clam")
			game.tidal_crossing._finish("")
			await _play(3.0)


func _prizes() -> void:
	if not game.arcade:
		return
	for won: int in [1, 3, 7]:
		game.arcade._mask = won
		if won == 7 and game.forge:
			game.tour.temper = Tour.Temper.FITTED
		if game.service and Record.PARTS.has(room):
			game.service.solved = won
		game.notice_time = 0.0
		await _play(1.0)
		await _read("%d games won" % Record.count_done(won), "5_prize" if won == 7 else "")
	if game.arcade._prize_ready():
		t.check(game.service.prize in game.link.goal(), "the ready part is the goal: " + game.link.goal())
		_stand(Vector2(0, 8), game.service_beacon.aim_point())
		await _play(0.5)
		await _read("at the boarding sign", "5_sign")
		_home()
		game.arcade.find_game()
		game.arcade.find_game()
		await _read("the part is put off")
		t.check(not game.service.prize in game.link.goal(), "J puts the part off")


func _end() -> void:
	# Portraits are work of their own: carry them home first.
	if game.hunt:
		_clean_to(0)
		await _play(1.0)
		await _read("bare floor, portraits missing")
		game.hunt.found = 7
		game.hunt._exposed = 0
		game.hunt.placed = 7
		game.link.refresh()
	else:
		_home()
		_clean_to(0)
	await _play(0.6)
	await _read("the last piece", "6_end")
	for seconds: float in [2.0, 4.0, 8.0, 6.0]:
		await _play(seconds)
		await _read("%.0f s later" % seconds)
	var door = game.doors.forward
	if not door.unlocked: # The Works need a clean Express, which this save has not.
		t.check(room == 7, "the way on is open")
		return
	var at: Vector2 = door.approach()
	_stand(at, Vector3(door.global_position.x, 1.6, door.global_position.z))
	await _play(0.5)
	await _read("at the door", "7_door")
