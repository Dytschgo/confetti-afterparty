extends SceneTree
## The ways between the Lobby, the halls, the Works and the Proprietor, walked
## in the real game: lose the fight, go to the Lobby, choose the fight at the
## door, lose, go to the last hall. From both the Works and the fight, take
## "Where to?" straight to a swept After Hours. Nothing may be lost on the way.
##   --headless --script res://verify/focused/place_choice.gd -- --save-dir=<new dir> [--part=1..3] [--from=<folder with a save>]
## --from plays a copy of a player's save instead of a staged one.
const Tests = preload("res://verify/focused/fixture.gd")
const Card = preload("res://ui/room_card.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Hall = preload("res://game/scale/field.gd")
const Sounds = preload("res://game/sounds.gd")
var t := Tests.new("place-choice")
var save := ""
var facts := {}


func _initialize() -> void:
	save = Tests.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not save.is_absolute_path():
		quit(2)
		return
	_run.call_deferred()


func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for file in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(file), to.path_join(file))
	for folder in DirAccess.get_directories_at(from):
		_copy(from.path_join(folder), to.path_join(folder))


func _open() -> Journey:
	var profile := Campaign.new()
	profile.open(save, true)
	var ledger := Ledger.new()
	ledger.setup(4819, profile.hotel_path)
	profile.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	return j if j.open(profile, ledger) else null


## Lobby, After Hours and Aurora clean, Ballroom unfinished, Works done once.
func _stage() -> Journey:
	var from := Tests.arg("from")
	if from:
		_copy(from, save)
		return _open()
	var j := _open()
	j.begin()
	for id in j.hotel.fields[0].points.size():
		j.hotel.fields[0].alive[id] = 0
	j.hotel.fields[0].left = 0
	j.kit.cash = 4321
	j.hotel.cash = 4321
	t.check(j.checkpoint(), "a clean Lobby")
	if not t.check(j.travel(1), "enter After Hours"):
		return null
	j.earn("remote")
	j.earn("skate")
	j.hotel.fan_on()
	j.hotel.ending = true
	var mask := PackedByteArray()
	mask.resize(j.hotel.fields[1].points.size())
	mask[0] = 1
	j.hotel.fields[1].restore(mask)
	t.check(not j.can_teleport(1, Journey.WORKS) and not j.can_teleport(1, Journey.FIGHT),
		"one scrap still locks After Hours from both places")
	mask[0] = 0
	j.hotel.fields[1].restore(mask)
	j.hotel.reward_clear()
	if not t.check(j.swept(1) and j.checkpoint(), "After Hours is 100% clean"):
		return null
	var field := Hall.new()
	field.setup(Journey.TOTALS[7], 5354, {}, true, true)
	field.remaining.fill(0)
	field.live_count = 0
	j.visited |= 1 << 7 | 1 << 2
	j._select(7)
	j.tour.removed = Journey.TOTALS[7] - 1
	if not t.check(j.tour.collect(1) and j.checkpoint(field.snapshot()) and j.record_valley_cleared(40_000_000), "stage the way to the Proprietor"):
		return null
	return j


func _facts(j: Journey) -> Dictionary:
	var gone := []
	for clock in j.clocks:
		gone.append(clock.removed)
	return {"gone": gone, "cash": j.kit.cash, "bag": j.kit.count, "pending": j.kit.pending(),
		"items": j.kit.items.keys(), "levels": j.kit.levels.duplicate(),
		"visited": j.visited, "lifetime": j.milestone.lifetime, "won": j.boss_defeated, "works": j.valley_cleared}


func _arrive(path: String, ready: Callable, what: String) -> bool:
	var stop := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < stop:
		await process_frame
		if current_scene and current_scene.scene_file_path == path and ready.call(current_scene):
			return t.check(true, what)
	return t.check(false, "%s: still at %s" % [what, current_scene.scene_file_path if current_scene else "nothing"])


func _kept(j: Journey, where: String) -> void:
	var now := _facts(j)
	for key: String in facts:
		t.check(now[key] == facts[key], "%s keeps %s: %s, was %s" % [where, key, str(now[key]).left(90), str(facts[key]).left(90)])


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
	await process_frame


func _lobby(what: String) -> bool:
	return await _arrive(Card.HOTEL, func(s) -> bool: return s.mode == "play" and s.journey != null and s.journey.current == 0 and not Card.busy(), what)


func _works(what: String) -> bool:
	return await _arrive(Card.FACTORY, func(s) -> bool:
		return s._active != null and s._active.has_signal("blackout_complete") and s._active.is_node_ready() and not Card.busy(), what)


func _fight(what: String) -> bool:
	if not await _arrive(Card.FACTORY, func(s) -> bool: return s._active != null and s._active.has_signal("fight_lost") and not Card.busy(), what):
		return false
	var boss = current_scene._active
	boss.ai_enabled = false
	boss.skip_intro()
	return true


## Falls, and takes a row of the card that then comes up.
func _lose(place: int, row := "PlacesButton") -> bool:
	var boss = current_scene._active
	boss.set_process(false)
	boss._hurt(99999.0, &"overhead", true)
	for i in 400:
		boss.step(1.0 / 60.0)
		if boss._hud.menu_open():
			break
	await process_frame
	await process_frame
	var rows: Array = boss._hud._menu_buttons.get_children().map(func(b): return String(b.name))
	var wanted: Button = boss._hud._menu_buttons.get_node_or_null(row)
	if not t.check(String(boss._hud.menu_kind()) == "defeat" and rows[0] in ["RetryButton", "HalfButton"] and "PlacesButton" in rows,
			"after a loss: try again or go somewhere else: %s" % [rows]):
		return false
	wanted.grab_focus()
	wanted.pressed.emit()
	await process_frame
	return _visit(boss._hud._settings, place)


## A row of "Where to?", which is open.
func _visit(menus: Node, place: int) -> bool:
	if menus.page != "rooms":
		menus.get_button("OtherRoomsButton").pressed.emit()
	var row: Button = menus.get_button("Visit%d" % place)
	if not t.check(row != null and not row.disabled, "%d is open in the choice" % place):
		return false
	row.pressed.emit()
	return true


## E at the Lobby's door, looking at it.
func _door() -> bool:
	var g = current_scene
	g.ledger.position = Vector3(0, 0, -8.3)
	g.ledger.yaw = 0.0
	g.ledger.pitch = 0.0
	g.update_pose()
	await process_frame
	t.check(g.venue.doors.facing(g.camera.global_position, -g.camera.global_basis.z) == g.venue.doors.forward, "stand at the door")
	return t.check(g.context_text() == "E  Choose a room", "the prompt offers the choice: " + g.context_text())


func _run() -> void:
	var j := _stage()
	if j == null:
		t.finish(self)
		return
	var hall := j.last_hall()
	facts = _facts(j)
	var part := int(Tests.arg("part")) if Tests.arg("part") else 1
	print("PLACES ", j.places(), " from ", j.current, " last hall ", hall)
	if part == 1:
		await _from_the_fight(j, hall)
	elif part == 2:
		await _from_the_works(j, hall)
	else:
		await _from_the_halls(j)
	if has_meta("room_card"):
		remove_meta("room_card")
		Card.rest(self)
		await Sounds.drain(self)
	t.finish(self)


func _launch(j: Journey, mode: String) -> void:
	set_meta("factory_launch", {"mode": mode, "low": true, "reduced": false, "volume": 0.0, "confetti": 0,
		"save_dir": j.profile.root, "journey": j, "campaign_return": true})
	change_scene_to_file(Card.FACTORY)


func _from_pause(place: int) -> bool:
	await _tap(KEY_ESCAPE)
	var menus = current_scene.pages.menus
	return t.check(menus != null and menus.page == "pause", "pause before visiting %d" % place) and _visit(menus, place)


## Esc, arrows and Enter in the finale. The fight may offer extra rows.
func _choose_after_hours(fight: bool) -> bool:
	var active = current_scene._active
	await _tap(KEY_ESCAPE)
	var menus = active._hud._settings if fight else active.hud.menus
	var places: Button = active._hud._menu_buttons.get_node_or_null("PlacesButton") if fight else menus.get_button("OtherRoomsButton")
	if not t.check(places != null and places.is_visible_in_tree(), "Esc offers Where to?"):
		return false
	for i in places.get_parent().get_child_count():
		if root.gui_get_focus_owner() == places:
			break
		await _tap(KEY_DOWN)
	if not t.check(root.gui_get_focus_owner() == places, "Down reaches Where to?"):
		return false
	await _tap(KEY_ENTER)
	var row: Button = menus.get_button("Visit1")
	if not t.check(menus.page == "rooms" and row != null and not row.disabled, "Where to? offers swept After Hours"):
		return false
	var ballroom: Button = menus.get_button("Visit2")
	t.check(ballroom != null and ballroom.disabled, "the unfinished Ballroom stays locked")
	await _tap(KEY_DOWN)
	if not t.check(root.gui_get_focus_owner() == row, "Down selects After Hours"):
		return false
	set_meta("room_card", true)
	await _tap(KEY_ENTER)
	var title: String = Card.live._face.get_child(0).words[0] if Card.live and Card.live._face.get_child_count() else ""
	t.check(title == Card.TEXT[1][0], "loading card shows After Hours: " + title)
	return await _arrive(Card.HOTEL, func(s) -> bool: return s.mode in ["title", "play"] and not Card.busy(), "the hotel loads")


func _after_hours(j: Journey, place: int) -> void:
	if Tests.arg("from"):
		return # Only the staged save guarantees these clean and unfinished rooms.
	var paper := j.fight_paper
	var record := j.proprietor.duplicate(true)
	# Cover both leaving a hall and returning to After Hours itself.
	if place == Journey.FIGHT:
		if not await _from_pause(1) or not await _arrive(Card.HOTEL, func(s) -> bool:
				return s.mode == "play" and s.journey == j and j.current == 1, "start the detour in After Hours"):
			return
		if not await _from_pause(place) or not await _fight("the fight begins"):
			return
	elif not await _from_pause(place) or not await _works("in the Works"):
		return
	if not await _choose_after_hours(place == Journey.FIGHT):
		return
	var g = current_scene
	if not t.check(g.mode == "play" and g.started and g.journey == j and j.current == 1
			and g.ledger.room == 1 and not has_meta("journey_session"),
			"%s to playable After Hours: mode=%s, room=%d, same session=%s" % [j.place_title(place), g.mode, g.ledger.room, g.journey == j]):
		return
	_kept(j, "After Hours")
	t.check(j.last_place() == place and j.fight_paper == paper and j.proprietor == record,
		"the detour keeps the last place, fight paper and record")
	var reopened := _open()
	if t.check(reopened != null and reopened.current == 1 and reopened.hotel.room == 1 and reopened.swept(1), "resume in swept After Hours"):
		_kept(reopened, "the save")
		t.check(reopened.last_finale == place and reopened.fight_paper == j.fight_paper and reopened.proprietor == j.proprietor,
			"the save keeps the last place, fight paper and record")


func _from_the_fight(j: Journey, hall: int) -> void:
	_launch(j, "boss")
	if not await _fight("the fight begins") or not await _lose(0) or not await _lobby("a lost fight leads back to the Lobby"):
		return
	var g = current_scene
	_kept(g.journey, "the Lobby")
	t.check(g.journey.last_place() == Journey.FIGHT and _open().last_finale == Journey.FIGHT, "the fight is the last place, on disk too")
	if g.journey.hotel.fields[0].left == 0:
		t.check(g.objective_text() == "Choose a room at the lit door", "the goal: " + g.objective_text())
	if not await _door():
		return
	await _tap(KEY_E)
	var menus = g.pages.menus
	if not t.check(g.mode == "places" and menus.page == "rooms", "E opens the choice, mode " + g.mode):
		return
	t.check(root.gui_get_focus_owner() == menus.get_button("Visit12"), "the fight has the focus")
	await _tap(KEY_ESCAPE)
	t.check(g.mode == "play" and not menus.visible, "Esc closes it again")
	await _tap(KEY_E)
	await _tap(KEY_ENTER)
	if not await _fight("Enter goes straight back to the fight") or not await _lose(hall):
		return
	if await _arrive(Card.HALL, func(s) -> bool: return s.journey != null and s.journey.current == hall and s.playing and not Card.busy(), "and a lost fight leads to the last hall"):
		_kept(current_scene.journey, "the hall")
		t.check(current_scene.journey.last_finale == 0, "the hall is the last place now")
		t.check(int(current_scene.journey.proprietor.losses) >= 2, "both losses are counted")
		await _after_hours(current_scene.journey, Journey.FIGHT)


func _from_the_works(j: Journey, hall: int) -> void:
	_launch(j, "valley")
	if not await _works("in the Works"):
		return
	current_scene._active._pause(true)
	await process_frame
	_visit(current_scene._active.hud.menus, 0)
	if not await _lobby("from the Works to the Lobby"):
		return
	_kept(current_scene.journey, "the Lobby")
	t.check(current_scene.journey.last_place() == Journey.WORKS, "the Works are the last place")
	if not await _door():
		return
	await _tap(KEY_E)
	await _tap(KEY_ENTER)
	if not await _works("and back to the Works by the door"):
		return
	current_scene._active._pause(true)
	await process_frame
	_visit(current_scene._active.hud.menus, hall)
	if await _arrive(Card.HALL, func(s) -> bool: return s.journey != null and s.journey.current == hall and s.playing and not Card.busy(), "from the Works to the last hall"):
		_kept(current_scene.journey, "the hall")
		await _after_hours(current_scene.journey, Journey.WORKS)


## Every hall that was reached: to the Lobby and back, by the rules of the save.
func _from_the_halls(j: Journey) -> void:
	if j.current != 0:
		t.check(j.travel(0), "to the Lobby first")
	for place in j.places():
		if place >= Journey.WORKS:
			continue
		if not t.check(j.can_reach(place) and j.travel(place), "the door leads to %s" % j.title(place)):
			continue
		t.check(j.travel(0) and (place == 1 or j.last_place() == place), "and %s is the last place in the Lobby" % j.title(place))
	var again := _open()
	_kept(again, "the save")
