extends SceneTree
## Keys can be moved, a double use is caught, prompts name the real key, and a
## controller reaches everything. The controller is simulated with
## InputEventJoypad events: this proves the wiring, not the feel of a real one.
const Fixture = preload("res://verify/focused/fixture.gd")
const Options = preload("res://game/options.gd")
const Controls = preload("res://game/controls.gd")
var t := Fixture.new("controls")
var headless := DisplayServer.get_name() == "headless"


func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if not Fixture.isolated_path(path) or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		quit(2)
		return
	if not headless:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run.call_deferred()


func _wait(frames := 3) -> void:
	for i in frames:
		await process_frame


## Key letters painted on signs in a room follow the player's keys too.
func _signs() -> void:
	var lever := Label3D.new()
	root.add_child(lever)
	Controls.scope = "arcade"
	Controls.sign_key(lever, "A", "%s  SUN")
	t.check(lever.text == "A  SUN", "a sign shows the normal key")
	Controls.use(Controls.moved_to("left", KEY_K, []))
	t.check(lever.text == "K  SUN", "a moved key is repainted on the sign: " + lever.text)
	Controls.use({})
	Controls.pad_active = true
	Controls._mark()
	t.check(lever.text == "SUN" and Controls.say("W to launch · Space to boost") == "L stick to launch · A to boost",
		"on a controller no wrong letter stays: %s, %s" % [lever.text, Controls.say("W to launch · Space to boost")])
	for pair in [["Hold & release Space to launch", "Hold & release A to launch"], ["W TO LAUNCH", "L stick TO LAUNCH"],
			["Your turn   ·   Repeat 4 beats (A S D F)", "Your turn   ·   Repeat 4 beats (D-pad)"],
			["Brake (S / Space) in the green bay", "Brake (L stick / A) in the green bay"],
			["Aligned   ·   Space or click to lower", "Aligned   ·   A to lower"], ["Inside Delivery Bay!   ·   Hold Space, click or S to stop", "Inside Delivery Bay!   ·   Hold A or L stick to stop"],
			["Lower it closer   ·   S", "Lower it closer   ·   L stick"], ["Move over the disc   ·   A / D", "Move over the disc   ·   L stick"],
			["Esc leaves at any time", "Menu leaves at any time"], ["The bell, Space or click", "The bell, A"],
			["Move the mouse or WASD to find a subject", "Move the R stick to find a subject"],
			["Frame a subject, scroll to zoom, then click to snap", "Frame a subject, LB or RB to zoom, then RT to snap"],
			["Steer into the A", "Steer into the A"], ["Hold Space or S to brake", "Hold A or L stick to brake"],
			["Click  Left flipper   ·   R-Click  Right flipper", "Click  Left flipper   ·   R-Click  Right flipper"]]:
		t.check(Controls.say(pair[0]) == pair[1], "a game line on a controller: " + Controls.say(pair[0]))
	t.check(Controls.label(Controls.LMB) == "RT", "the right trigger is the main button")
	Controls.cross_triggers(true)
	t.check(Controls.label(Controls.LMB) == "LT" and Controls.label(Controls.RMB) == "RT", "at the pinball table each trigger has its own side")
	Controls._mode = "arcade"
	Controls._source(Controls.LT, true)
	t.check(Controls._pad_down.get(Controls.LT) == Controls.LMB, "the left trigger works the left flipper")
	Controls._let_go()
	Controls.cross_triggers(false)
	Controls.pad_active = false
	Controls._mark()
	Controls.scope = "rooms"
	lever.free()


func _phys(frames := 3) -> void:
	for i in frames:
		await physics_frame


func _key(code: int, pressed: bool) -> void:
	var event: InputEvent
	if code < 0:
		event = InputEventMouseButton.new()
		event.button_index = -code
	else:
		event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: int) -> void:
	_key(code, true)
	await _wait(2)
	_key(code, false)
	await _wait(2)


func _pad(button: int, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button as JoyButton
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(button: int) -> void:
	_pad(button, true)
	await _wait(2)
	_pad(button, false)
	await _wait(2)


func _lean(axis: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis as JoyAxis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _open(path: String) -> Node:
	if current_scene:
		var old := current_scene
		current_scene = null
		old.queue_free()
		await _wait(3)
	var scene: Node = load(path).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _wait(8)
	return scene


func _bindings() -> void:
	var moved: Array[String] = []
	var keys := Controls.moved_to("forward", KEY_E, moved)
	Controls.use(keys)
	t.check(Controls.bound("forward") == KEY_E and Controls.bound("use") == KEY_W and Controls.bound("riposte") == KEY_W and "use" in moved,
			"a key in use changes places, in the rooms and in the fight: %s" % [moved])
	t.check(Controls.clean({"forward": KEY_E}) == {}, "a doubled key in a save is refused")
	t.check(Controls.clean({"use": KEY_ESCAPE, "x": 3, "find": "F"}) == {}, "an unusable key in a save is refused")
	t.check(Controls.clean(JSON.parse_string(JSON.stringify(keys))) == keys, "the keys survive the save file")
	for id: String in Controls.ACTIONS:
		for code in [KEY_T, KEY_Q, KEY_W, KEY_TAB, KEY_SPACE, KEY_SHIFT, Controls.LMB, Controls.RMB, -8]:
			Controls.use({})
			var set_ := Controls.moved_to(id, code)
			if code != Controls.ACTIONS[id][1] and set_.get(id) != code:
				t.check(false, "%s can move to %s: %s" % [id, code, set_])
	t.check(true, "every action can take a free, a used and a mouse key")
	Controls.use({"forward": KEY_T})
	Controls.scope = "arcade"
	t.check(Controls._to_canon.rooms[KEY_T] == KEY_W and Controls._to_canon.rooms[KEY_W] == KEY_T, "no key is lost for the games in the halls")
	Controls.scope = "rooms"
	Controls.use(Controls.moved_to("skill1", KEY_C))
	for pair in [["E  Unload    B  Supplies", "E  Unload    B  Supplies"], ["Tap Q   ·   Hold to repeat", "Tap C   ·   Hold to repeat"],
			["Gold Q rings", "Gold C rings"], ["C  Overdrive", "Q  Overdrive"], ["Shockwave V   ·   +1 m", "Shockwave V   ·   +1 m"],
			["A promising start", "A promising start"], ["I found a key", "I found a key"]]:
		t.check(Controls.say(pair[0]) == pair[1], "prompt %s -> %s" % [pair[0], Controls.say(pair[0])])
	Controls.use({})


## Every line in the source that names a key must follow a player who moved all
## of them. The games write their own controls and are read in _signs().
func _source_lines() -> void:
	var binds := {}
	var free := [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10]
	for id: String in ["use", "shop", "find", "skill1", "skill2", "skill3", "collector", "shortcut", "games", "finds"]:
		binds[id] = free.pop_front()
	Controls.use(binds)
	t.check(Controls.label(KEY_E) == "F1" and Controls.label(KEY_I) == "F10", "ten keys moved for the source check")
	var literal := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	# A letter on its own that is a word, a grade or a direction is no key.
	var letter := RegEx.create_from_string("(?<![\\w’'.›%/+-])(E|B|Q|G|I|J|F|V)(?![\\w’'.&%–-])")
	var spoken := RegEx.create_from_string("\\bI (?!to |for a guest)[a-z]|(Room|Motor|Hall|Door|Shockwave|Platform) [A-Z]\\b")
	var drawn := RegEx.create_from_string("\\[[A-Z]\\] ?")
	var seen := 0
	for path in _scripts("res://game") + _scripts("res://ui"):
		if "/activities/" in path or "/boss/" in path or "/tests/" in path or "/buried/" in path or path.ends_with("controls.gd") or path.ends_with("orrery_trials.gd") or path.ends_with("incident_gallery.gd"):
			continue
		for row in FileAccess.get_file_as_string(path).split("\n"):
			if row.strip_edges().begins_with("#"):
				continue
			for hit in literal.search_all(row):
				# "[B] Supplies" is drawn as a key, through Controls.token().
				var words := drawn.sub(hit.get_string(1), "", true)
				if words.begins_with("^") or words.strip_edges().length() < 2 or not " " in words or letter.search(words) == null or spoken.search(words):
					continue
				seen += 1
				var left := letter.search(Controls.say(words))
				t.check(left == null, "%s names the player's own key: %s" % [path.get_file(), Controls.say(words)])
	t.check(seen > 60, "%d lines with a key read" % seen)
	Controls.use({})


func _scripts(folder: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			found.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		found.append_array(_scripts(folder.path_join(inner)))
	return found


## The card for a find names keys in the player's own words.
func _find_card() -> void:
	var card: Node = load("res://game/discoveries.gd").new()
	card.set("reduced_motion", true)
	root.add_child(card)
	card.hotel(&"remote", 0.0, false)
	var open = card.current
	t.check("press E beside" in open.body.text, "the find card names the key to use: " + open.body.text)
	Controls.use({"use": KEY_T})
	t.check("press T beside" in open.body.text, "a moved key changes on the open card: " + open.body.text)
	Controls.use({})
	Controls.pad_active = true
	Controls._mark()
	t.check("press A beside" in open.body.text, "the card on a controller: " + open.body.text)
	Controls.pad_active = false
	Controls._mark()
	t.check(open.button.find_children("*", "Label", true, false).is_empty(), "the button says only what it does")
	open.dismiss()
	card.queue_free()


func _run() -> void:
	Controls.install(self)
	_signs()
	_source_lines()
	_find_card()
	Controls.install(self)
	_bindings()
	var game := await _open("res://main.tscn")
	# The title by controller alone.
	await _press(JOY_BUTTON_DPAD_DOWN)
	t.check(Controls.pad_active, "the first press takes up the controller")
	game._menu_action("new_game")
	await _wait(5)
	game.set_mode("play")
	await _wait(3)
	# Keyboard: Walk forward moved to T, through the settings page itself.
	game.set_mode("pause")
	game._menu_action("settings")
	await _wait(2)
	var panel = game.pages.menus.find_child("SettingsPanel", true, false)
	panel.open("Controls")
	panel._keys["forward"].pressed.emit()
	await _tap(KEY_T)
	t.check(game.ledger.settings.get("keys", {}) == {"forward": KEY_T} and panel._keys.forward.text == "T", "the settings page moves a key: %s" % [game.ledger.settings.get("keys")])
	panel._keys["use"].pressed.emit()
	await _tap(KEY_B)
	t.check(Controls.bound("use") == KEY_B and Controls.bound("shop") == KEY_E and "Supplies" in panel._word.text, "a double use is caught and told: " + panel._word.text)
	panel._keys["attack"].pressed.emit()
	await _tap(KEY_ESCAPE)
	t.check(Controls.bound("attack") == Controls.LMB and panel.is_visible_in_tree(), "Esc keeps the old key and stays in the menu")
	game.set_mode("play")
	await _wait(3)
	var from: Vector3 = game.ledger.position
	_key(KEY_W, true)
	await _phys(12)
	_key(KEY_W, false)
	t.check(from.distance_to(game.ledger.position) < 0.01, "the old key no longer walks")
	_key(KEY_T, true)
	await _phys(12)
	_key(KEY_T, false)
	t.check(from.distance_to(game.ledger.position) > 0.2, "the new key walks")
	await _tap(KEY_E)
	t.check(game.mode == "shop", "the moved key opens the shop")
	await _tap(KEY_E)
	t.check(game.mode == "play", "and closes it")
	Options.change(self, game.ledger.settings, "keys", {"attack": KEY_G, "shortcut": Controls.LMB})
	_key(KEY_G, true)
	t.check(Controls.mouse(MOUSE_BUTTON_LEFT) and game._pickup_pressed, "a key can stand in for the left mouse button")
	_key(KEY_G, false)
	t.check(not Controls.mouse(MOUSE_BUTTON_LEFT), "and lets it go")
	Options.change(self, game.ledger.settings, "keys", {})
	# Controller in the hotel.
	from = game.ledger.position
	var yaw: float = game.ledger.yaw
	_lean(JOY_AXIS_LEFT_Y, 1.0)
	await _phys(12)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	t.check(from.distance_to(game.ledger.position) > 0.2, "the left stick walks")
	from = game.ledger.position
	_lean(JOY_AXIS_LEFT_Y, -0.5)
	await _phys(12)
	var half: float = from.distance_to(game.ledger.position)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	t.check(half > 0.05 and half < 0.55, "half a stick walks slowly: %.2f m" % half)
	_lean(JOY_AXIS_RIGHT_X, 1.0)
	await _wait(12)
	_lean(JOY_AXIS_RIGHT_X, 0.0)
	t.check(absf(wrapf(game.ledger.yaw - yaw, -PI, PI)) > 0.2, "the right stick looks round")
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	t.check(Controls.mouse(MOUSE_BUTTON_LEFT), "the right trigger vacuums")
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	t.check(not Controls.mouse(MOUSE_BUTTON_LEFT), "and stops")
	game.ui.hud._set_prompt("E  Unload $35    B  Supplies")
	var ask = game.ui.hud.prompt_panel
	var tip: Dictionary = game.ui.hud.toasts._tips.keyB.said
	var caps := [Controls.token(ask.key), ask.word, Controls.token(tip.key), tip.title]
	t.check(caps == ["A", "Unload", "Pad up", "Supplies"], "prompts name the buttons: %s" % [caps])
	await _press(JOY_BUTTON_START)
	t.check(game.mode == "pause", "Menu pauses")
	var first := root.gui_get_focus_owner()
	await _press(JOY_BUTTON_DPAD_DOWN)
	var second := root.gui_get_focus_owner()
	_lean(JOY_AXIS_LEFT_Y, 1.0)
	await _wait(3)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	await _wait(2)
	t.check(first != second and root.gui_get_focus_owner() not in [first, second], "the cross and the stick move through a menu")
	await _press(JOY_BUTTON_B)
	t.check(game.mode == "play", "B goes back")
	game.set_mode("pause")
	game._menu_action("settings")
	await _wait(2)
	panel = game.pages.menus.find_child("SettingsPanel", true, false)
	var page: String = panel.page
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	t.check(panel.page != page, "RB turns the settings page")
	panel.open("Sound")
	panel.first().grab_focus()
	var loud: float = panel.volume.value
	await _press(JOY_BUTTON_DPAD_LEFT)
	t.check(panel.volume.value < loud, "the cross moves a slider")
	await _tap(KEY_DOWN)
	t.check(not Controls.pad_active, "a key takes the keyboard names back")
	# A hall.
	var journey = game.journey
	journey.visited = 2047
	journey._select(3)
	set_meta("journey_session", journey)
	var hall := await _open("res://game/scale/grand_tour.tscn")
	for i in 60:
		await process_frame
		if hall.playing:
			break
	if not hall.playing:
		hall.link.page("")
		hall._resume()
	await _wait(4)
	var at: Vector3 = hall.eye.position
	_lean(JOY_AXIS_LEFT_Y, 1.0)
	await _phys(15)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	t.check(at.distance_to(hall.eye.position) > 0.2, "hall: the stick walks, playing %s" % hall.playing)
	await _press(JOY_BUTTON_DPAD_UP)
	t.check(not hall.playing, "hall: the cross opens Supplies")
	await _press(JOY_BUTTON_B)
	t.check(hall.playing, "hall: B closes it")
	# A game in a hall.
	var profile = load("res://game/campaign.gd").new()
	profile.open(t.arg("save-dir").path_join("games"), true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819, profile.hotel_path)
	profile.check_hotel(hotel)
	journey = load("res://game/campaign/journey.gd").new()
	journey.collection = true
	journey.open(profile, hotel)
	journey.begin()
	journey.visited = 2047
	journey._select(4)
	set_meta("journey_session", journey)
	hall = await _open("res://game/scale/grand_tour.tscn")
	await _wait(20)
	if not hall.playing:
		hall._resume()
	var arcade = hall.arcade
	var stand: Vector2 = arcade._floor.landmarks["site_1"]
	arcade._mask = 1
	hall.eye.position = Vector3(stand.x, hall.eye.position.y, stand.y)
	hall.eye.look_at(arcade._floor.targets[1])
	await _wait(3)
	arcade.try_enter()
	# Headless starts immediately. A rendered first visit loads, then waits at the guide.
	if not headless:
		var deadline := Time.get_ticks_msec() + 30000
		while arcade.active() and not arcade._guide and Time.get_ticks_msec() < deadline:
			await process_frame
		if not t.check(arcade._guide != null and arcade._guide_first, "game: first visit opens the guide"):
			t.finish(self)
			return
		await _press(JOY_BUTTON_A)
	var attempt = arcade._attempt
	if not t.check(attempt != null and arcade._guide == null and attempt.can_process(), "game: ready for input"):
		t.finish(self)
		return
	t.check(Controls.scope == "arcade" and Controls.label(KEY_SPACE) == "A", "a game has its own buttons")
	_lean(JOY_AXIS_LEFT_X, -1.0)
	await _wait(3)
	t.check(attempt._down.has(KEY_A), "game: the stick steers")
	_lean(JOY_AXIS_LEFT_X, 0.0)
	await _wait(3)
	t.check(not attempt._down.has(KEY_A), "game: and lets go")
	await _press(JOY_BUTTON_START)
	t.check(not arcade.active() and Controls.scope == "rooms", "game: Menu leaves")
	# The Works and the fight.
	set_meta("factory_launch", {"mode": "valley", "confetti": 0, "low": true, "save_dir": "", "campaign_return": false})
	var host := await _open("res://game/factory/factory_host.tscn")
	var works = host._active
	for i in 200:
		await process_frame
		if works.phase == "explore":
			break
	var spot: Vector3 = works.camera.global_position
	_lean(JOY_AXIS_LEFT_Y, -1.0)
	await _phys(20)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	t.check(spot.distance_to(works.camera.global_position) > 0.2, "Works: the stick walks, %s" % works.phase)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	t.check(works._suction, "Works: the trigger vacuums")
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _press(JOY_BUTTON_START)
	t.check(works._paused, "Works: Menu pauses")
	await _press(JOY_BUTTON_B)
	t.check(not works._paused, "Works: B goes on")
	set_meta("factory_launch", {"mode": "boss", "confetti": 1000000000, "low": true, "save_dir": "", "campaign_return": false})
	host = await _open("res://game/factory/factory_host.tscn")
	var fight = host._active
	fight.skip_intro()
	await _wait(10)
	t.check(Controls.scope == "fight" and Controls.label(KEY_TAB) == "R3", "fight: its own buttons")
	t.check(fight._hud._key_width("C") <= 28.0 and fight._hud._key_width("X") <= 28.0, "fight: a button name leaves the skill in view: %.0f px" % fight._hud._key_width("C"))
	t.check(fight._hud._strong.has_char("→".unicode_at(0)) and fight._hud._strong.has_char("↑".unicode_at(0)), "fight: the arrows are in the font")
	_lean(JOY_AXIS_LEFT_Y, -1.0)
	await _phys(3)
	t.check(fight._move_input().y < -0.9, "fight: the stick moves")
	_pad(JOY_BUTTON_B, true)
	await _wait(30)
	t.check(fight._wants_sprint(), "fight: hold B to sprint")
	_pad(JOY_BUTTON_B, false)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	await _wait(20)
	await _press(JOY_BUTTON_B)
	t.check(fight._dodge_total > 0.0, "fight: tap B to roll")
	await _press(JOY_BUTTON_START)
	t.check(fight._paused, "fight: Menu pauses")
	await _press(JOY_BUTTON_B)
	await _wait(3)
	t.check(not fight._paused, "fight: B goes on")
	t.finish(self)
