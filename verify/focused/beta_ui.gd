extends "res://verify/focused/controls.gd"
## Drive the pause menu and five real cabinets with Godot input events.
## Stage the venue, approach pose, Express prerequisites and a spoken line.
const Campaign := preload("res://game/campaign.gd")
const Ledger := preload("res://game/ledger.gd")
const Journey := preload("res://game/campaign/journey.gd")
const Record := preload("res://game/campaign/activity_record.gd")
const Show := preload("res://ui/show.gd")
const Neon := preload("res://ui/shows/neon.gd")
const Express := preload("res://ui/shows/express.gd")
const Gallery := preload("res://verify/focused/menu_gallery.gd")


func _run() -> void:
	t.case_name = "beta-ui"
	var path := t.work_dir("beta-ui")
	if path.is_empty():
		t.finish(self)
		return
	await _visit(path.path_join("ocean"), Record.OCEAN)
	await _visit(path.path_join("neon"), Record.NEON)
	await _visit(path.path_join("orbit"), Record.ORBIT)
	await _visit(path.path_join("express"), Record.EXPRESS)
	t.finish(self)


func _visit(path: String, room: int) -> void:
	var profile := Campaign.new()
	profile.open(path, true)
	var hotel := Ledger.new()
	hotel.setup(4819, profile.hotel_path)
	profile.check_hotel(hotel)
	var journey := Journey.new()
	journey.collection = true
	journey.open(profile, hotel)
	journey.begin()
	journey.visited = 2047
	hotel.settings["text_size"] = 1.3
	journey._select(room)
	set_meta("journey_session", journey)
	var hall := await _open("res://game/scale/grand_tour.tscn")
	for frame in 240:
		if hall.playing:
			break
		await process_frame
	if not t.check(hall.playing, "arrived in " + journey.title(room)):
		return
	if room == Record.OCEAN:
		await _menu(hall)
	await _play(hall, room, 0 if room == Record.ORBIT else 1)
	if room == Record.EXPRESS:
		await _play(hall, room, 2)


func _play(hall: Node, room: int, site: int) -> void:
	var arcade = hall.arcade
	if room == Record.EXPRESS:
		arcade._mask = (1 << site) - 1 # Stage only the preceding cabinets as cleared.
	var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
	hall.eye.position = Vector3(stand.x, hall.eye.position.y, stand.y)
	hall.eye.look_at(arcade._floor.targets[site])
	await _press(JOY_BUTTON_A)
	# Headless opens immediately. With a renderer, the first visit loads
	# asynchronously and stops at the tutorial until the player presses A.
	if not headless:
		var deadline := Time.get_ticks_msec() + 30000
		while arcade.active() and not arcade._guide and Time.get_ticks_msec() < deadline:
			await process_frame
		if not t.check(arcade._guide != null and arcade._guide_first, "first visit opens the tutorial"):
			return
		await _press(JOY_BUTTON_A)
		if not t.check(arcade._guide == null, "A starts the game from the first guide"):
			return
	if not t.check(arcade.active() and arcade._site == site and arcade._attempt != null and Controls.scope == "arcade",
			"A enters " + arcade.NAMES[room][site]):
		return
	if site == 1:
		await _captions(hall, room)
	if room == Record.OCEAN:
		await _guide(arcade)
	elif room == Record.NEON:
		await _drift(arcade)
	elif room == Record.ORBIT:
		await _crystals(arcade._attempt)
	elif site == 1:
		await _trunks(arcade)
	else:
		await _summit(arcade._attempt)
	await _press(JOY_BUTTON_START)
	var view = hall.pages.subtitles
	t.check(not arcade.active() and Controls.scope == "rooms" and hall.playing and not view._activity
			and view.plate.get_parent() == view._lane, "Menu leaves the game and restores the room caption lane")


func _captions(hall: Node, room: int) -> void:
	var arcade = hall.arcade
	var view = hall.pages.subtitles
	var voice = hall._audio.story
	voice.play_story(&"story_aurora_door")
	await _wait(5)
	var words: String = voice.story_caption()
	var before: Rect2 = view.plate.get_global_rect()
	if not t.check(not words.is_empty() and view.line.text == words and view.plate.is_visible_in_tree()
			and view.line.get_theme_font_size("font_size") == roundi(view.FONT_SIZE * 1.3),
			"a live narrator line uses large text during play"):
		return
	await _press(JOY_BUTTON_LEFT_STICK)
	if not t.check(arcade._guide != null, "replay opens while the narrator is speaking"):
		return
	await _wait()
	var fault := Gallery.guide_caption_fault(arcade._guide, view)
	t.check(not fault and view.line.text == words and view.plate.is_visible_in_tree()
			and view.plate.get_global_rect().end.y < arcade._guide.card.get_global_rect().position.y,
			"the complete sentence clears the guide and stays above the dimmer " + fault)
	if room == Record.OCEAN:
		arcade._show_guide(false)
		await _wait(5)
		t.check(view.line.text == words and arcade._guide.is_ancestor_of(view.plate)
				and not Gallery.guide_caption_fault(arcade._guide, view), "replacing a guide retains the live sentence")
		hall.journey.hotel.settings.subtitles = false
		await _wait()
		t.check(not view.plate.is_visible_in_tree(), "disabling subtitles also hides the guide caption")
		hall.journey.hotel.settings.subtitles = true
		await _wait(5)
		t.check(view.plate.is_visible_in_tree() and view.line.text == words, "reenabling subtitles restores the current line")
	await _press(JOY_BUTTON_A)
	await _wait()
	t.check(arcade._guide == null and view.plate.get_parent() == view._lane and view.line.text == words
			and view.plate.get_global_rect().is_equal_approx(before), "continuing restores the original activity caption bounds")


func _click_at(point: Vector2, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	click.pressed = down
	click.position = root.get_final_transform() * point
	click.global_position = click.position
	Input.parse_input_event(click)
	Input.flush_buffered_events()


func _drag_to(from: Vector2, to: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = root.get_final_transform() * to
	move.global_position = move.position
	move.relative = move.position - root.get_final_transform() * from
	Input.parse_input_event(move)
	Input.flush_buffered_events()


func _menu(hall: Node) -> void:
	await _press(JOY_BUTTON_START)
	var first := root.gui_get_focus_owner()
	t.check(not hall.playing and first != null and first.has_focus(true), "Menu puts visible focus in Pause")
	await _press(JOY_BUTTON_DPAD_DOWN)
	var second := root.gui_get_focus_owner()
	t.check(second and second != first and second.has_focus(true), "D-pad moves visible focus")
	var settings: Button = hall.pages.menus.get_button("SettingsButton")
	var pos := settings.get_global_transform_with_canvas() * (settings.size * 0.5)
	for down in [true, false]:
		_click_at(pos, down)
	await _wait()
	var slider := root.gui_get_focus_owner()
	if t.check(hall.pages.mode == "settings" and slider is HSlider and not slider.has_focus(true)
			and not Controls.pad_active, "pointer opens Settings without a focus frame"):
		await _tap(KEY_TAB)
		var next := root.gui_get_focus_owner()
		t.check(next and next != slider and next.has_focus(true), "Tab restores visible focus")
		await _press(JOY_BUTTON_B)
		t.check(hall.pages.mode == "pause", "B returns from Settings to Pause")
	await _press(JOY_BUTTON_B)
	t.check(hall.playing and not root.gui_get_focus_owner(), "B releases menu focus back to the hall")


func _guide(arcade) -> void:
	var attempt = arcade._attempt
	var spec := "H  How to   ·   R  Retry   ·   Esc  Leave"
	var hints: Array = attempt.screen.deco_parse(spec)
	t.check(hints == [[["L3"], "How to"], [["X"], "Retry"], [["Menu"], "Leave"]],
			"controller lists replay, retry and leave: %s" % [hints])
	await _directions(attempt.screen)
	await _steer(-1.0)
	t.check(attempt._down.has(KEY_A), "the left stick steers before the guide")
	await _press(JOY_BUTTON_LEFT_STICK)
	if t.check(arcade._guide != null, "L3 reopens the tutorial on the controller"):
		var age: float = attempt.game.age
		await _steer(0.0)
		t.check(attempt.game.age == age and not attempt._down.has(KEY_A), "the guide freezes play but still releases steering")
		await _press(JOY_BUTTON_A)
		await _phys()
		t.check(arcade._guide == null and arcade._attempt == attempt and attempt.game.age > age,
				"A continues the same attempt")
	else:
		_lean(JOY_AXIS_LEFT_X, 0.0)
	await _tap(KEY_H)
	t.check(arcade._guide != null and [["H"], "How to"] in attempt.screen.deco_parse(spec)
			and Show.cue_key("W") == "W",
			"H reopens the tutorial and restores the keyboard hint")
	await _tap(KEY_ESCAPE)
	t.check(arcade._guide == null and arcade._attempt == attempt, "Escape resumes a replayed guide")
	Controls.use(Controls.moved_to("retry", KEY_H))
	await _tap(KEY_R)
	t.check(arcade._guide != null and [["R"], "How to"] in attempt.screen.deco_parse(spec),
			"moving Retry to H leaves replay on R and shows the new key")
	await _tap(Controls.LMB)
	t.check(arcade._guide == null and arcade._attempt == attempt, "a pointer click resumes the game")
	Controls.use({})


func _directions(screen: Control) -> void:
	# Measure the caps drawn at the spacing of the crane lesson. Four equal
	# "L stick" labels used to overprint one another and gave no direction.
	var caps: Array[Rect2] = []
	var row := Show.new(func(on: Control, _time: float) -> void:
		caps.clear()
		for key in ["A", "D", "W", "S"]:
			caps.append(Show.key(on, Vector2(24 + caps.size() * 34, 24), key)))
	root.add_child(row)
	await _wait()
	row.free()
	t.check(caps.size() == 4 and not caps[0].intersects(caps[1]) and not caps[1].intersects(caps[2])
			and not caps[2].intersects(caps[3]), "controller caps fit the tutorial row")
	var keys := []
	for key in ["A", "D", "W", "S"]:
		keys.append(Show.cue_key(key))
	t.check(keys == ["L←", "L→", "L↑", "L↓"] and Controls.token("WASD") == "L stick",
			"tilts show their direction, distinct from L3 and the whole stick")
	var cue := [["key", "A", true], ["key", "D", false], ["key", "W", false], ["key", "S", true],
			["icon", "swing", Color.WHITE, 26.0], ["key", "Space", false]]
	t.check(screen.deco_parts_w(cue) <= 330, "the four directions, swing and lower fit the crane cue")


func _steer(value: float) -> void:
	_lean(JOY_AXIS_LEFT_X, value)
	# Controls samples the stick once per process frame, even when several
	# physics ticks run together on a slow frame.
	await process_frame
	await _phys()


func _drift(arcade) -> void:
	var kart = arcade._attempt
	var hints: Array = kart.screen.deco_parse(kart.screen._action)
	await _press(JOY_BUTTON_LEFT_STICK)
	t.check(arcade._guide != null and [["RB"], "Drift"] in hints
			and Neon.drift_keys().map(Show.cue_key) == ["RB", "L→"], "the drift lesson and race show RB")
	await _press(JOY_BUTTON_A)
	_pad(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _steer(1.0)
	t.check(kart.game.slide_held and kart._down.has(KEY_D), "hold RB to drift while steering right")
	_pad(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _steer(0.0)
	t.check(not kart.game.slide_held and not kart._down.has(KEY_D), "releasing RB and the stick ends the drift")
	await _tap(KEY_H)
	t.check(arcade._guide != null and Neon.drift_keys() == ["Shift", "D"], "keyboard still teaches Shift and D")
	await _tap(KEY_H)


func _trunks(arcade) -> void:
	var game = arcade._attempt.game
	var screen = arcade._attempt.screen
	var hints: Array = screen.deco_parse(screen._action)
	t.check(hints == [[["View"], "Select"], [["L stick"], "Slide"], [["B"], "Undo"]],
			"the puzzle shows how to select, slide and undo on a controller: %s" % [hints])
	t.check("View" in screen.accessibility_name and "L stick" in screen.accessibility_name
			and "L3" in screen.accessibility_name and "Menu" in screen.accessibility_name,
			"spoken puzzle instructions match the controller: " + screen.accessibility_name)
	await _press(JOY_BUTTON_BACK)
	t.check(game.selected_trunk == 1 and not arcade._guide, "View still cycles trunks in Suitcase 101")
	await _press(JOY_BUTTON_LEFT_STICK)
	t.check(arcade._guide != null and game.selected_trunk == 1 and "Slide them aside" in arcade._guide.accessibility_name,
			"L3 teaches sliding without changing the selected trunk")
	await _press(JOY_BUTTON_LEFT_STICK)
	t.check(not arcade._guide and game.selected_trunk == 1, "a second L3 continues the puzzle")
	await _press(JOY_BUTTON_BACK)
	t.check(game.selected_trunk == 2, "View continues cycling after the guide")
	var x: int = game.trunks[2].x
	_lean(JOY_AXIS_LEFT_X, 1.0)
	await _wait()
	_lean(JOY_AXIS_LEFT_X, 0.0)
	await _wait()
	t.check(game.trunks[2].x == x + 1 and game.moves == 1, "a stick tilt slides the selected trunk")
	await _press(JOY_BUTTON_B)
	t.check(game.trunks[2].x == x and game.moves == 0, "B undoes the slide")
	await _press(JOY_BUTTON_A)
	t.check(game.selected_trunk == 0, "A returns to Suitcase 101")
	await _press(JOY_BUTTON_A)
	t.check(game.selected_trunk == 1, "A on Suitcase 101 finds the first blocking trunk")
	await _press(JOY_BUTTON_A)
	await _tap(KEY_TAB)
	t.check(game.selected_trunk == 1 and [["Drag"], "Slide"] in screen.deco_parse(screen._action)
			and "Drag" in screen.accessibility_name and Express.cards(1)[0][1] == "Drag them aside",
			"Tab and mouse instructions remain on keyboard")
	await _trunk_pointer(arcade)


func _board(game) -> Array:
	var cells: Array = game.trunks.map(func(trunk): return Vector2i(trunk.x, trunk.y))
	return [game.moves, game.selected_trunk, game.score, cells, game.undo_stack.duplicate(true)]


func _trunk_pointer(arcade) -> void:
	var attempt = arcade._attempt
	var game = attempt.game
	var bay = attempt._view._velvet
	var axis: Vector2 = bay.slide_axis(2, true)
	var tip: Vector2 = bay.trunk_center(2) + axis
	var x: int = game.trunks[2].x
	_click_at(tip, true)
	t.check(game.selected_trunk == 2 and game.moves == 0 and attempt._drag == 2,
			"pressing the right end picks up Navy Steamer without sliding it")
	var before := _board(game)
	await _tap(KEY_H)
	t.check(arcade._guide != null and _board(game) == before, "H opens How to without moving Navy Steamer")
	_click_at(tip, false)
	await _phys()
	t.check(arcade._guide != null and _board(game) == before,
			"releasing behind How to preserves the board, selection, moves, score and undo history (moves %d, x %d)"
			% [game.moves, game.trunks[2].x])
	await _tap(KEY_H)
	if not t.check(not arcade._guide and arcade._attempt == attempt and attempt._drag < 0 and attempt._down.is_empty()
			and _board(game) == before, "the same puzzle resumes unchanged with no held input"):
		return
	_click_at(tip, true)
	_click_at(tip, false)
	t.check(game.moves == 1 and game.trunks[2].x == x + 1, "a fresh tap on that end slides Navy Steamer right")
	await _phys(12)
	var center: Vector2 = bay.trunk_center(2)
	_click_at(center, true)
	_drag_to(center, center - axis)
	t.check(game.moves == 2 and game.trunks[2].x == x, "a drag slides Navy Steamer left before release")
	_click_at(center - axis, false)
	t.check(game.moves == 2 and attempt._drag < 0, "releasing the drag adds no extra move")


func _crystals(attempt) -> void:
	var game = attempt.game
	var screen = attempt.screen
	Controls.use({"attack": KEY_F11, "jump": KEY_F10})
	await _steer(-1.0)
	t.check([["L stick"], "Aim"] in screen.deco_parse(screen._action), "only the left stick is shown for pad aim")
	t.check(game.lane == -1 and game.lane == game.next_lane(), "the stick lines up the first gold crystal")
	_lean(JOY_AXIS_RIGHT_X, 1.0)
	await process_frame
	_lean(JOY_AXIS_RIGHT_X, 0.0)
	t.check(game.lane == -1, "right stick motion leaves the selected lane alone")
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	t.check(game.lane == -1 and game.shot_hit and game.score == 1 and game.shot_at.x < 0.0,
			"RT fires down the selected lane: lane %d, shot %s, score %d" % [game.lane, game.shot_at, game.score])
	await _steer(0.0)
	await _phys(30)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_A)
	t.check(game.lane == 1 and game.shot_hit and game.shot_at.x > 0.0, "A fires down the opposite lane despite keyboard remaps")
	Controls.use({})
	await _phys(30)
	var centre := root.get_visible_rect().get_center()
	_click_at(centre, true)
	t.check(not Controls.pad_active and game.lane == 0 and game.shot_hit and is_zero_approx(game.shot_at.x),
			"a centre click takes aim back from the pad without prior mouse motion")
	t.check([["Mouse", Controls.token("A D")], "Aim"] in screen.deco_parse(screen._action),
			"the mouse and steering keys return to the aim strip")
	var left := Vector2(centre.x * 0.2, centre.y)
	_drag_to(centre, left)
	_click_at(left, false)
	t.check(game.lane == -1, "mouse motion aims at the next left crystal")
	await _phys(30)
	Controls.use({"attack": KEY_F11})
	await _tap(KEY_F11)
	t.check(game.lane == -1 and game.shot_hit and game.shot_at.x < 0.0,
			"remapped attack fires at the sight: lane %d, shot %s" % [game.lane, game.shot_at])
	Controls.use({})


func _summit(attempt) -> void:
	var game = attempt.game
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _steer(-1.0)
	t.check(attempt._down.has(KEY_A) and attempt._pointer_drive == 1, "the cabinet receives RT and left together")
	t.check(game.cart_speed > 0.0 and game.cart_steer < 0.0,
			"RT drives while the left stick steers left (speed %.2f, steer %.2f)" % [game.cart_speed, game.cart_steer])
	var speed: float = game.cart_speed
	await _steer(1.0)
	await _phys(6)
	t.check(attempt._down.has(KEY_D) and not attempt._down.has(KEY_A), "the stick reverses while RT stays down")
	t.check(game.cart_speed > speed and game.cart_steer > 0.0,
			"holding RT keeps accelerating through a right turn (speed %.2f, steer %.2f)" % [game.cart_speed, game.cart_steer])
	speed = game.cart_speed
	await _steer(0.0)
	await _phys(12)
	t.check(game.cart_speed > speed and absf(game.cart_steer) < 0.1 and attempt._down.is_empty(),
			"centering the stick straightens the cart while RT keeps driving")
	speed = game.cart_speed
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _phys()
	t.check(game.cart_speed < speed and not attempt._pointer_drive and attempt._down.is_empty(),
			"releasing RT and the stick lets the cart coast with no held controls")
	var left := root.get_visible_rect().size * Vector2(0.1, 0.5)
	var right := root.get_visible_rect().size * Vector2(0.9, 0.5)
	_click_at(left, true)
	await _phys(10)
	t.check(game.cart_steer < 0.0 and game.cart_speed > speed, "holding the mouse on the left drives and steers left")
	_drag_to(left, right)
	await _phys(10)
	t.check(game.cart_steer > 0.0, "moving the held mouse across the track steers right")
	_click_at(right, false)
	speed = game.cart_speed
	_key(KEY_W, true)
	_key(KEY_A, true)
	await _phys(10)
	t.check(game.cart_steer < 0.0 and game.cart_speed > speed, "W and A drive and steer left after mouse release")
	_key(KEY_A, false)
	_key(KEY_W, false)
