extends Node

const Field = preload("res://game/paper_field.gd")
const Ledger = preload("res://game/ledger.gd")
const Venue = preload("res://game/venue.gd")
const Bank = preload("res://game/buried/campaign_bank.gd")
const Pile = preload("res://game/buried/packed_pile.gd")
const DRIVER_INPUT_DEVICE := 270
# Packed trial: the 1 x 3 m strip beside the runway, X 2.5..3.5 and Z 2.5..5.5.
const PACKED_CUT := Rect2i(60, 54, 4, 12)
# Doorway view toward the strip from the dance-floor entry spawn.
const PACKED_CUT_YAW := -0.656
# Reserved corridors of packed recipe 2: entry, station apron, fan lane, skate branch and remote runway.
const PACKED_WAYPOINTS: Array[Vector2] = [Vector2(0.0, 7.9), Vector2(0.0, 6.4), Vector2(-3.25, 6.35),
	Vector2(-7.05, 6.4), Vector2(3.0, 6.4), Vector2(4.0, 6.6), Vector2(0.0, 4.25), Vector2(0.0, -2.5),
	Vector2(-3.5, -2.5), Vector2(-5.7, -2.5), Vector2(0.0, -5.75), Vector2(3.25, -5.75), Vector2(6.35, -5.75),
	Vector2(6.1, -7.5)]

var game
var output_dir := ""
var held := {}
var broken := false
var last_mouse := Vector2.ZERO
var marks := {}
var voice_lines: Array[StringName] = []
var initial_time := 0
var failed_pick := {}
# A headless rehearsal checks the route logic without drawing or capturing.
var rehearsal := false

func _input(event: InputEvent) -> void:
	if not output_dir.is_empty() and event.device != DRIVER_INPUT_DEVICE \
			and (event is InputEventKey or event is InputEventMouse):
		get_viewport().set_input_as_handled()

func run(root, walkthrough: String, phase: String, perf_file: String) -> void:
	game = root
	initial_time = Time.get_ticks_msec()
	rehearsal = DisplayServer.get_name() == "headless" and "--rehearsal" in OS.get_cmdline_user_args() \
		and AudioServer.get_driver_name() == "Dummy" and perf_file.is_empty()
	if DisplayServer.get_name() == "headless" and not rehearsal:
		fail("The graphical driver needs a Windows desktop session")
		return
	var no_focus := rehearsal or DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS)
	if no_focus and not rehearsal:
		# Native Windows clicks can take mouse capture before Godot dispatches them.
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	if not perf_file.is_empty():
		await benchmark(perf_file)
		return
	output_dir = walkthrough
	DirAccess.make_dir_recursive_absolute(output_dir)
	if not expect(no_focus and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "walkthrough starts in a no-focus window with a free pointer"):
		return
	marks.desktop = {"godot_focus_at_start": get_window().has_focus(), "rehearsal_headless": rehearsal}
	# Several physics ticks can run before the next rendered frame. Apply each
	# relative aim correction before computing the next one.
	Input.use_accumulated_input = false
	game.cleaner_voice.line_started.connect(func(id: StringName): voice_lines.append(id))
	Engine.time_scale = 1.0 if "--real-time" in OS.get_cmdline_user_args() else 3.0
	await frames(5)
	if not rehearsal and game.journey:
		# The native title builds Supplies asynchronously, then the pause menu.
		# Even a short Continue must let that work finish before shutdown.
		if not expect(await wait_until(func(): return game.pages.shop != null and game.pages.menus != null \
				and not game.pages.shop.visible, 300), "Supplies and pause menu ready on the title"):
			return
	match phase:
		"fresh", "lobby":
			await walkthrough_route(phase == "lobby")
		"reopen":
			await reopened()
		"interrupt", "finish-unload", "paid-reopen":
			await reopen_unload(phase)
		"packed-fresh":
			await packed_route()
		"packed-reopen":
			await packed_reopen()
		"packed-ending-reopen":
			await packed_ending_reopen()
		"packed-cleared":
			await packed_staged_clear()
		_:
			fail("Unsupported walkthrough phase: " + phase)
			return
	if not broken:
		marks.desktop.godot_focus_at_end = get_window().has_focus()
		marks.desktop.pointer_at_end = Input.mouse_mode
		if not expect(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
				"walkthrough ends with a free pointer (mode %d)" % Input.mouse_mode):
			return
		if not expect(rehearsal or DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS),
				"walkthrough retains its no-focus window setting"):
			return
		marks.voice_lines = voice_lines
		write_json(output_dir.path_join(phase + "-result.json"), {"status": "pass", "milestones": marks, "snapshot": summary()})
		print("Walkthrough passed: ", phase)
		if phase == "interrupt" or phase == "finish-unload":
			get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		else:
			game.shutdown()

func fail(detail: String) -> void:
	if broken:
		return
	broken = true
	printerr("Walkthrough failure: ", detail)
	if not output_dir.is_empty():
		write_json(output_dir.path_join("failure.json"), {"reason": detail, "snapshot": summary()})
		if DisplayServer.get_name() != "headless":
			await shot("failure")
	if is_instance_valid(game):
		game.shutdown(1)
	else:
		get_tree().quit(1)

func expect(condition: bool, detail: String) -> bool:
	if not condition:
		fail(detail)
	return condition

func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func wait_until(condition: Callable, ticks_max: int) -> bool:
	for i in ceili(ticks_max * 3.0 / Engine.time_scale):
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()

func wait_for_cleaner(id: StringName) -> bool:
	# The mixer plays in wall time even during an accelerated rehearsal.
	# Allow the current clip to finish and the voices to take their turn.
	var seconds: float = game.cleaner_voice.pace.PAIR_BREAK + 1.0
	for speaker: AudioStreamPlayer in [game.narrator_voice.speaker, game.cleaner_voice.speaker]:
		if speaker.playing:
			seconds += speaker.stream.get_length()
	var deadline := Time.get_ticks_msec() + ceili(seconds * 1000.0)
	while game.cleaner_voice.pending_id == id and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return voice_lines.has(id)

func inject(event: InputEventFromWindow) -> void:
	event.device = DRIVER_INPUT_DEVICE
	event.window_id = get_window().get_window_id()
	if rehearsal and event is InputEventMouseMotion:
		# The zero-area headless window rescales pointer motion. Feed the game's own look handler.
		game._input(event)
		return
	Input.parse_input_event(event)

func key_event(code: int, down: bool) -> void:
	if bool(held.get(code, false)) == down:
		return
	held[code] = down
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	inject(event)

func tap(code: int) -> void:
	key_event(code, true)
	await ticks(2)
	key_event(code, false)
	await frames(2)

func button_event(down: bool, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	inject(event)

func mouse(at: Vector2, movement: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = movement
	inject(event)

func select_campaign(saved: bool) -> bool:
	var start := game.ui.get_button("StartButton") as Button
	var resume := game.ui.get_button("ResumeButton") as Button
	if not expect(game.mode == "title" and start != null and resume != null \
			and start.text == "New game" and not start.disabled and resume.text == "Continue" \
			and resume.disabled == (not saved), "campaign title matches saved progress"):
		return false
	return await click_button("ResumeButton" if saved else "StartButton")

func click_button(id: String) -> bool:
	var button := game.ui.get_button(id) as Button
	if (button == null or not button.is_visible_in_tree()) and game.pages != null and game.pages.menus != null:
		button = game.pages.menus.get_button(id) as Button
	return await click_control(button, id)

func click_control(button: Button, id: String, select_row := false) -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled:
		fail("Missing or disabled menu button " + id)
		return false
	if rehearsal:
		# Headless has no GUI picking. A pointer selects a Supplies row by focus,
		# whereas emitting its pressed signal would buy it like Enter.
		if select_row:
			button.grab_focus()
		else:
			button.pressed.emit()
		await frames(5)
		return true
	var local: Vector2 = button.get_global_rect().get_center()
	var at: Vector2 = button.get_global_transform().affine_inverse() * local
	at = button.get_global_transform_with_canvas() * at
	mouse(at, at - last_mouse)
	last_mouse = at
	await frames(2)
	button_event(true, at)
	button_event(false, at)
	await frames(5)
	return true

func look(yaw: float, pitch: float) -> void:
	var scalar: float = game.MOUSE_SCALE * game.ledger.settings.sensitivity
	var dyaw := wrapf(yaw - game.ledger.yaw, -PI, PI)
	var movement := Vector2(-dyaw, game.ledger.pitch - pitch) / scalar
	mouse(get_viewport().get_visible_rect().size * 0.5, movement)

func aim(point: Vector2) -> void:
	var difference: Vector2 = point - position2()
	var surface: float = game.ledger.fields[game.ledger.room].surface_height(point)
	look(atan2(-difference.x, -difference.y), -atan2(game.camera.global_position.y - surface, difference.length()))

func position2() -> Vector2:
	return game.flat(game.ledger.position)

func walk(point: Vector2, tolerance := 0.21) -> bool:
	var start := position2()
	if game.venue.furniture_at(point, game.PLAYER_RADIUS):
		return false
	if clear_walk_segment(start, point):
		return await stride(point, tolerance)
	var candidates: Array[Vector2] = [start, point]
	var detours: Array[Rect2] = []
	for rect: Rect2 in game.venue.furniture:
		detours.append(rect.grow(game.PLAYER_RADIUS + 0.24))
	if game.ledger.room == 1 and game.ledger.bank != null:
		detours.append(Bank.FOOTPRINT.grow(game.PLAYER_RADIUS + 0.30))
	for rect in detours:
		var bounds := Vector2(11.82, 10.18) if game.ledger.room == 1 else Vector2(8.5, 9.40)
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y),
				rect.end, Vector2(rect.position.x, rect.end.y)]:
			if corner.abs().x < bounds.x and corner.abs().y < bounds.y and not game.venue.furniture_at(corner, game.PLAYER_RADIUS):
				candidates.append(corner)
	if packed_room():
		candidates.append_array(PACKED_WAYPOINTS)
	var distance: Array[float] = []
	var previous: Array[int] = []
	var visited: Array[bool] = []
	distance.resize(candidates.size())
	distance.fill(INF)
	previous.resize(candidates.size())
	previous.fill(-1)
	visited.resize(candidates.size())
	visited.fill(false)
	distance[0] = 0.0
	for _step in candidates.size():
		var current := -1
		for index in candidates.size():
			if not visited[index] and distance[index] < INF and (current < 0 or distance[index] < distance[current]):
				current = index
		if current < 0 or current == 1:
			break
		visited[current] = true
		for next in candidates.size():
			var length := distance[current] + candidates[current].distance_to(candidates[next])
			if not visited[next] and length < distance[next] and clear_walk_segment(candidates[current], candidates[next]):
				distance[next] = length
				previous[next] = current
	if previous[1] < 0:
		return false
	var route: Array[Vector2] = []
	var back := 1
	while previous[back] > 0:
		back = previous[back]
		route.push_front(candidates[back])
	for waypoint: Vector2 in route:
		if not await stride(waypoint, 0.10):
			return false
	return await stride(point, tolerance)

func clear_walk_segment(from: Vector2, to: Vector2) -> bool:
	for rect: Rect2 in game.venue.furniture:
		var box: Rect2 = rect.grow(game.PLAYER_RADIUS)
		if not box.intersects(Rect2(from, to-from).abs(), true):
			continue
		var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
		for i in corners.size():
			if Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % 4]) != null:
				return false
	var terrain: Variant = game.dance_terrain()
	if terrain == null:
		return true
	var spacing: float = Pile.CELL_SIZE * 0.4 if packed_room() else Bank.CELL_SIZE * 0.4
	var steps := maxi(1, ceili(from.distance_to(to) / spacing))
	for step in range(steps + 1):
		if not terrain.can_stand_at(from.lerp(to, float(step) / steps), game.PLAYER_RADIUS):
			return false
	return true

func packed_room() -> bool:
	return game.ledger.room == 1 and game.ledger.packed != null

func stride(point: Vector2, tolerance: float) -> bool:
	if game.mode != "play":
		return false
	for i in ceili(660.0 / Engine.time_scale):
		var diff := point - position2()
		if diff.length() <= tolerance:
			key_event(KEY_W, false)
			await ticks(1)
			return true
		look(atan2(-diff.x, -diff.y), -0.39)
		key_event(KEY_W, true)
		await get_tree().physics_frame
	key_event(KEY_W, false)
	return false

func work_point(point: Vector2) -> bool:
	var distance := position2().distance_to(point)
	if distance < 0.37 or distance > (3.55 if game.ledger.level("vacuum") else 2.50) or blocked_aim(position2(), point):
		var width := 11.6 if game.ledger.room == 1 else 8.2
		var depth := 9.8 if game.ledger.room == 1 else 9.15
		var station: Vector2 = game.venue.station()
		var approach := Vector2(0.0, 1.36 if absf(point.y + 1.36) <= depth else -1.36)
		var positioned := false
		for offset: Vector2 in [approach, Vector2(1.36, 0.0), Vector2(-1.36, 0.0), -approach]:
			var stand := (point + offset).clamp(Vector2(-width, -depth), Vector2(width, depth))
			if stand.distance_to(station) < 1.22:
				stand = Vector2(station.x + 1.46, station.y - 0.81)
			if not blocked_aim(stand, point) and await walk(stand) and not blocked_aim(position2(), point):
				positioned = true
				break
		if not positioned:
			failed_pick = {"target": str(point), "position": str(position2()), "reason": "No reachable stance with a clear aim"}
			return false
	aim(point)
	await ticks(2)
	var field = game.ledger.fields[game.ledger.room]
	var left: int = field.left
	var at := get_viewport().get_visible_rect().size * 0.5
	for _i in ceili(55.0 * 3.0 / Engine.time_scale):
		if field.left < left:
			break
		# A desktop focus change can clear simulated held inputs between ticks.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			button_event(true, at)
		await get_tree().physics_frame
	var collected: bool = field.left < left
	if not collected:
		failed_pick = {"aim": str(game.floor_aim()), "cooldown": game.collect_wait,
			"pressed": Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "focused": get_window().has_focus(),
			"mode": game.mode, "unloading": game.ledger.unload_elapsed}
	button_event(false, at)
	return collected

func blocked_aim(standing_at: Vector2, point: Vector2) -> bool:
	var eye := Vector3(standing_at.x, game.camera.global_position.y, standing_at.y)
	var field = game.ledger.fields[game.ledger.room]
	var target := Vector3(point.x, field.surface_height(point, game.ledger.loose_exclusion()), point.y)
	if not field.clear_sight(eye, target):
		return true
	if packed_room():
		# Loose paper is reachable only along a line of sight that clears the packed pile.
		var hit: Variant = game.packed_aim(eye, target - eye)
		return hit != null and eye.distance_to(hit.position) < eye.distance_to(target) - 0.05
	if game.ledger.room != 1 or game.ledger.bank == null:
		return false
	return game.bank_aim(eye, (target - eye).normalized()) != null

func station() -> bool:
	var p: Vector2 = game.venue.station()
	if game.near_station():
		return true
	if packed_room():
		return await walk(Pile.STATION_APRON, 0.25)
	return await walk(p + Vector2(0.0, -1.31), 0.25)

func unload() -> bool:
	if game.ledger.bag_units() == 0:
		return true
	if not await station():
		fail("Could not reach the cleanup station")
		return false
	var cash: int = game.ledger.cash
	var pending: int = game.ledger.pending
	# Packed pieces pay one cent each. Whole dollars are paid and the remainder carries over.
	var cents: int = game.ledger.packed_bag + game.ledger.packed_carry
	await tap(KEY_E)
	if not await wait_until(func(): return game.ledger.bag_units() == 0, 115):
		fail("Unloading timed out")
		return false
	@warning_ignore("integer_division")
	return expect(game.ledger.cash == cash + pending + cents / Ledger.PACKED_CENTS_PER_DOLLAR and game.ledger.pending == 0 \
		and game.ledger.packed_carry == cents % Ledger.PACKED_CENTS_PER_DOLLAR, "Unloading must pay the displayed pending amount exactly once")

func clear_range(first: int, end: int, stop: Callable, lane_only := false) -> bool:
	var field = game.ledger.fields[game.ledger.room]
	var failures := 0
	for iteration in 2200:
		if stop.call():
			return true
		if game.ledger.bag_full():
			if not await unload():
				return false
		var best := -1
		var best_dist := INF
		var here := position2()
		var covered: Callable = game.ledger.loose_exclusion() if packed_room() else Callable()
		for id in range(first, end):
			if not field.alive[id] or (covered.is_valid() and covered.call(id)):
				continue
			var p: Vector2 = field.points[id]
			if lane_only and not field.in_lane(p):
				continue
			var dist := p.distance_squared_to(here)
			if dist < best_dist:
				best = id
				best_dist = dist
		if best < 0:
			break
		if await work_point(field.points[best]):
			failures = 0
		else:
			failures += 1
			if failures > 2:
				return expect(false, "Could not collect paper ID %d at %s from %s (%s)" % [best, field.points[best], here, failed_pick])
	return expect(stop.call(), "Cleaning route stopped before target")

func buy(id: String) -> bool:
	if not expect(await station(), "reach the station before buying " + id):
		return false
	if game.mode != "shop":
		await tap(KEY_B)
	var price: int = Ledger.UPGRADES[id][2][0]
	var cash: int = game.ledger.cash
	if not expect(game.mode == "shop" and game.ledger.level(id) == 0 and cash >= price, "ready to buy " + id):
		return false
	if game.journey:
		var shop = game.pages.shop
		if not expect(game.pages.mode == "shop" and shop != null and shop.is_visible_in_tree(), "B opens Supplies"):
			return false
		var row_id := "Buy_" + str(Ledger.Supplies.HOTEL.get(id, id))
		var row := shop.find_child(row_id, true, false) as Button
		if not await click_control(row, row_id, true):
			return false
		if not expect(row.has_focus() and game.ledger.cash == cash and game.ledger.level(id) == 0,
				"select " + id + " without buying it"):
			return false
		if not await click_control(shop.find_child("BuyButton", true, false) as Button, "BuyButton"):
			return false
	elif not await click_button("Upgrade_" + id):
		return false
	return expect(game.ledger.level(id) == 1 and game.ledger.cash == cash - price,
		"buy %s once for $%d" % [id, price])

func walkthrough_route(lobby_only: bool) -> void:
	if not expect(game.mode == "title" and game.ledger.revision == 0, "fresh title and isolated save"):
		return
	await shot("00-title")
	if not await select_campaign(false):
		return
	if not expect(await wait_until(func(): return game.mode == "play", 95), "start returns to gameplay"):
		return
	if not expect(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "automated gameplay leaves the pointer free"):
		return
	if not expect(await wait_for_cleaner(&"start"), "cleaner speaks after starting a fresh shift"):
		return
	await shot("01-lobby-before")
	await tap(KEY_ESCAPE)
	if not expect(game.mode == "pause" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "pause leaves the pointer free"):
		return
	if not expect(get_viewport().gui_get_focus_owner() is BaseButton, "pause sets visible keyboard focus"):
		return
	var previous: Vector2 = position2()
	key_event(KEY_W, true)
	await ticks(12)
	key_event(KEY_W, false)
	if not expect(previous == position2(), "paused inputs must not move player"):
		return
	if not await click_button("SettingsButton"):
		return
	if not expect(game.mode == "settings", "settings opened from pause"):
		return
	await tap(KEY_ESCAPE)
	if not await click_button("ResumeButton"):
		return
	if not expect(game.mode == "play" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "resume leaves the pointer free"):
		return
	var lobby = game.ledger.fields[0]
	if not await clear_range(0, lobby.points.size(), func(): return game.ledger.cash + game.ledger.pending >= Ledger.FIRST_TOOL_COST):
		return
	if not await unload():
		return
	await tap(KEY_B)
	await shot("02-shop")
	if not await buy("vacuum"):
		return
	if not expect(game.ledger.level("vacuum") == 1 and game.ledger.cash == 0, "exact first tool price earned and paid"):
		return
	marks.first_tool_ms_wall = Time.get_ticks_msec() - initial_time
	await tap(KEY_ESCAPE)
	if lobby_only:
		await shot("03-vacuum")
		return
	if not await clear_range(0, lobby.points.size(), func(): return game.ledger.cash + game.ledger.pending >= 85):
		return
	if not await unload():
		return
	var original_radius: float = game.ledger.radius()
	if not await buy("width"):
		return
	if not expect(game.ledger.level("width") == 1 and game.ledger.radius() > original_radius, "width upgrade changes collection"):
		return
	await tap(KEY_ESCAPE)
	var initial_left: int = lobby.left
	if not await clear_range(0, lobby.points.size(), func(): return lobby.left < initial_left):
		return
	if not expect(game.ledger.level("width") == 1, "upgraded tool exercised"):
		return
	# In the connected hotel the last pickup opens the gate and pays the
	# clear bonus together. Check the whole balance, including both finds.
	var earned: int = lobby.points.size() * game.ledger.piece_value()
	if game.journey:
		earned += game.lobby.FINDS.size() * game.lobby.TIP
	var spent: int = Ledger.FIRST_TOOL_COST + Ledger.UPGRADES["width"][2][0]
	if not await clear_range(0, lobby.points.size(), func(): return game.ledger.gate_open()):
		return
	marks.gate_open = true
	if not await clear_range(0, lobby.points.size(), func(): return lobby.left == 0):
		return
	if not expect(game.ledger.cash + game.ledger.pending == earned - spent + 150, "full-clear reward precisely $150 once"):
		return
	if not expect(game.ledger.cleared[0], "full-clear badge"):
		return
	if not await unload():
		return
	await shot("03-lobby-clear")
	if not await enter_dance_floor():
		return
	if not expect(await wait_for_cleaner(&"dance"), "cleaner reacts at the dance floor reveal"):
		return
	await shot("04-dance-before")
	var dance = game.ledger.fields[1]
	if not await frame_relic_drift():
		return
	await shot("14-relic-drift-before")
	if not await clear_range(dance.relic_begin, dance.pile_begin, func(): return dance.remaining(dance.relic_begin, dance.pile_begin) == 0):
		return
	if not await frame_relic_drift():
		return
	await shot("15-relic-drift-cleared")
	if not expect(game.venue.relic_display.visible and await station(), "relic appears at cleanup station"):
		return
	var display_at: Vector3 = game.venue.relic_display.global_position + Vector3(0, 0.55, 0)
	var display_offset: Vector3 = display_at - game.camera.global_position
	look(atan2(-display_offset.x, -display_offset.z), atan2(display_offset.y, Vector2(display_offset.x, display_offset.z).length()))
	await ticks(3)
	await shot("05-relic")
	if not await clear_range(dance.remote_begin, dance.relic_begin, func(): return game.ledger.remote):
		return
	if not await clear_range(0, dance.pile_begin, func(): return dance.lane_obstructions() == 0, true):
		return
	if not expect(await walk(Field.FAN_PILE + Vector2(-0.7, 0.8)), "approach stage fan"):
		return
	look(0.28, -0.32)
	await ticks(3)
	await shot("06-fan-before")
	await tap(KEY_E)
	if not expect(await wait_until(func(): return game.fan_time > 0.0, 90), "normal E interaction starts stage fan"):
		return
	look(1.24, -0.30)
	await ticks(16)
	await shot("07-fan-moving")
	if not expect(await wait_until(func(): return game.ledger.fan, 160), "fan transfers pile into lane"):
		return
	if not expect(game.ledger.lane_left() == Field.PILE, "fan preserves all pile IDs"):
		return
	if not await frame_lane():
		return
	await shot("08-fan-lane")
	if not await clear_range(dance.pile_begin, dance.points.size(), func(): return game.ledger.ending):
		return
	if not expect(game.ledger.lane_left() == 0 and game.ledger.ending, "sweep lane to ending"):
		return
	await shot("09-ending")
	if not await frame_lane():
		return
	await shot("10-lane-clean")
	if not await unload():
		return
	var before_bonus: int = game.ledger.cash
	await tap(KEY_ESCAPE)
	if not expect(game.ledger.cash == before_bonus, "pause does not change economy"):
		return
	marks.finished_ms_wall = Time.get_ticks_msec() - initial_time
	marks.time_scale = Engine.time_scale
	marks.full_clear = true

func enter_dance_floor() -> bool:
	var approach: Vector2 = game.venue.doors.forward.approach() if game.journey else game.venue.door() + Vector2(0, 0.42)
	if not expect(game.mode == "play" and await walk(approach, 0.15), "reach lobby exit"):
		return false
	if game.journey:
		look_toward(game.venue.doors.forward.global_position + Vector3.UP * 1.6)
		await ticks(2)
	if not expect(game.near_door(), "face the lobby exit within reach"):
		return false
	await tap(KEY_E)
	if game.journey:
		if not expect(game.mode == "door" and game.pages.mode == "door" and game.pages.target == 1,
				"E opens the dance floor report"):
			return false
		if not await click_button("TravelButton"):
			return false
	return expect(await wait_until(func(): return game.mode == "play" and game.ledger.room == 1 and not game.Card.busy(), 180),
		"cross room gate through normal interaction")

func frame_relic_drift() -> bool:
	if not expect(await walk(Field.RELIC + Vector2(0.0, 2.2), 0.16), "reach the relic drift viewpoint"):
		return false
	look(0.0, -0.55)
	await ticks(3)
	return true

func frame_lane() -> bool:
	if not expect(await walk(Vector2(0.0, 4.25), 0.18), "reach the lane comparison viewpoint"):
		return false
	look(0.0, -0.32)
	await ticks(3)
	return true

func reopened() -> void:
	var first := FileAccess.get_file_as_string(output_dir.path_join("fresh-result.json"))
	var result: Variant = JSON.parse_string(first)
	if not expect(result is Dictionary, "fresh route result available"):
		return
	if not expect(game.mode == "title" and game.ledger.revision > 0, "returning title loads saved shift"):
		return
	var current: Dictionary = JSON.parse_string(JSON.stringify(summary()))
	for key in result.snapshot:
		if not expect(current[key] == result.snapshot[key], "restart preserves " + str(key)):
			return
	if not await select_campaign(true):
		return
	if not expect(game.mode == "play" and game.ledger.ending and game.ledger.relic, "resume cleared fan lane with relic"):
		return
	if not expect(game.ledger.cleared[0], "reopened badge"):
		return
	await shot("11-reopened")

func reopen_unload(phase: String) -> void:
	if phase == "interrupt":
		if not expect(game.ledger.revision == 0, "unload route uses a second fresh save"):
			return
		if not await select_campaign(false):
			return
		var field = game.ledger.fields[0]
		if not await clear_range(0, field.points.size(), func(): return game.ledger.bag == 8):
			return
		if not expect(await station(), "reach station with partial bag"):
			return
		await tap(KEY_E)
		if not expect(game.ledger.unload_elapsed >= 0.0 and game.ledger.cash == 0 and game.ledger.bag == 8, "close mid-unload before payment"):
			return
		await shot("12-unload-interrupted")
		return
	var previous_phase := "interrupt" if phase == "finish-unload" else "finish-unload"
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join(previous_phase + "-result.json")))
	if not expect(result is Dictionary and game.ledger.revision > 0, "second route has earlier snapshot"):
		return
	var current: Dictionary = JSON.parse_string(JSON.stringify(summary()))
	for key in result.snapshot:
		if not expect(current[key] == result.snapshot[key], "unload reopen preserves " + str(key)):
			return
	if not expect(game.ledger.unload_elapsed < 0.0, "in-progress unload is cancelled on reopen"):
		return
	if not await select_campaign(true):
		return
	if phase == "finish-unload":
		if not await unload():
			return
		if not expect(game.ledger.cash == 8 and game.ledger.bag == 0, "restarted unload pays exactly $8"):
			return
		await shot("13-unload-completed")
	else:
		await tap(KEY_E)
		if not expect(game.ledger.cash == 8 and game.ledger.pending == 0 and game.ledger.unload_elapsed < 0.0, "already paid bag cannot pay twice"):
			return

func summary() -> Dictionary:
	var state := {"cash": game.ledger.cash, "bag": game.ledger.bag, "pending": game.ledger.pending, "room": game.ledger.room,
		"relic": game.ledger.relic, "remote": game.ledger.remote, "fan": game.ledger.fan, "lane_left": game.ledger.lane_left(),
		"remaining": [game.ledger.fields[0].left, game.ledger.fields[1].left], "ending": game.ledger.ending,
		"room_cleared": game.ledger.cleared,
		"mask_sha256": [Marshalls.raw_to_base64(game.ledger.fields[0].alive).sha256_text(), Marshalls.raw_to_base64(game.ledger.fields[1].alive).sha256_text()],
		"vacuum": game.ledger.level("vacuum"), "width": game.ledger.level("width")}
	if game.ledger.packed != null:
		# The packed bitset and the legacy masks above are tracked independently.
		state.packed_live = game.ledger.packed.live_count
		state.packed_bag = game.ledger.packed_bag
		state.packed_carry = game.ledger.packed_carry
		state.packed_mask_sha256 = packed_sha()
	return state

func packed_sha() -> String:
	return Marshalls.raw_to_base64(game.ledger.packed.spent_mask()).sha256_text()

func shot(name: String) -> void:
	if rehearsal:
		await get_tree().process_frame
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image and not image.is_empty():
		if image.save_png(output_dir.path_join(name + ".png")) != OK:
			printerr("Screenshot write failed: ", name)

func write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "  "))
	else:
		printerr("Could not write ", path)

func metric(samples: Array[float], fraction: float) -> float:
	return samples[mini(samples.size() - 1, maxi(0, ceili(samples.size() * fraction) - 1))]

func benchmark(path: String) -> void:
	var stats := {}
	var field = game.ledger.fields[1]
	var initial_pieces: int = field.points.size()
	var initial_stack_height := 0.0
	for height: float in field.heights:
		initial_stack_height = maxf(initial_stack_height, height)
	var adapter := RenderingServer.get_video_adapter_name()
	var process_start := Time.get_ticks_usec()
	var boot_ms: int = game.first_ready_ms
	var viewport_size := DisplayServer.window_get_size()
	await RenderingServer.frame_post_draw
	var first_draw_ms := Time.get_ticks_msec()
	await frames(90)
	output_dir = path.get_base_dir()
	await shot("low-graphics-floor" if game.ledger.settings.low_graphics else "standard-graphics-floor")
	for workload in ["idle", "camera", "sweeping", "fan", "unloading"]:
		var frame_times: Array[float] = []
		var time_started := Time.get_ticks_usec()
		var time_previous := time_started
		var worked := 0
		var fan_requested := false
		var duration := 3500000 if workload != "fan" else 3800000
		while Time.get_ticks_usec() - time_started < duration:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var seconds := (now - time_started) / 1000000.0
			frame_times.append((now - time_previous) / 1000.0)
			time_previous = now
			match workload:
				"camera":
					look(seconds * 2.0, -0.25 + sin(seconds * 2.0) * 0.18)
				"sweeping":
					look(sin(seconds * 2.1) * 0.55, -0.48)
					if worked < int(seconds / game.ledger.cadence()):
						var p := Vector2(-3.6 + fmod(worked * 0.87, 8.4), 5.3 - fmod(worked * 0.72, 10.0))
						game.collect(p)
						worked += 1
				"fan":
					if not fan_requested:
						game.start_fan()
						fan_requested = true
				"unloading":
					if worked == 0:
						game.ledger.position = Vector3(game.venue.station().x, 0.0, game.venue.station().y - 1.35)
						game.update_pose()
						if game.ledger.bag == 0:
							for id in 16:
								game.collect(field.points[id])
						game.interact()
						worked = game.ledger.bag
		frame_times.sort()
		stats[workload] = {"p95_ms": metric(frame_times, 0.95), "p99_ms": metric(frame_times, 0.99),
			"worst_ms": frame_times.back(), "frames": frame_times.size(), "sorted_frame_ms": frame_times,
			"paper_remaining": field.left, "pending": game.ledger.pending}
		if workload == "fan" and not expect(await wait_until(func(): return game.ledger.fan, 30), "benchmark fan must finish the gust"):
			return
		if workload == "unloading" and not expect(await wait_until(func(): return game.ledger.bag == 0 and game.ledger.cash > 0, 35),
			"benchmark unload must complete its payout before leaving the station"):
			return
	await benchmark_close_fan(path.get_base_dir(), stats, field.left)
	var index_results := benchmark_index(field)
	if not expect(index_results.equivalent, "indexed search must exactly match naive scan"):
		return
	var room_size: Vector2 = Venue.ROOM_SIZES[1]
	write_json(path, {"adapter": adapter, "renderer": "gl_compatibility", "width": viewport_size.x,
		"height": viewport_size.y, "pieces": initial_pieces, "low": game.ledger.settings.low_graphics,
		"room_meters": [room_size.x, room_size.y], "initial_max_stack_m": initial_stack_height,
		"load_ms_engine_clock": boot_ms, "first_driver_usec": process_start, "seed": game.ledger.seed_value,
		"first_draw_ms_engine_clock": first_draw_ms,
		"workloads": stats, "spatial_query": index_results})
	print("Benchmark complete: ", initial_pieces, " pieces")
	get_tree().quit()

func benchmark_close_fan(directory: String, stats: Dictionary, remaining: int) -> void:
	game.ledger.position = Vector3(8.6, 0.0, -5.35)
	game.update_pose()
	look(0.0, -0.06)
	await frames(90)
	output_dir = directory
	await shot("close-fan")
	var samples: Array[float] = []
	var started := Time.get_ticks_usec()
	var previous := started
	while previous - started < 3500000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		samples.append((now - previous) / 1000.0)
		previous = now
	samples.sort()
	stats["close_fan"] = {"p95_ms": metric(samples, 0.95), "p99_ms": metric(samples, 0.99),
		"worst_ms": samples.back(), "frames": samples.size(), "sorted_frame_ms": samples,
		"paper_remaining": remaining, "pending": game.ledger.pending}

func benchmark_index(field) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = game.ledger.seed_value
	var queries: Array[Vector2] = []
	for _i in 90:
		queries.append(Vector2(rng.randf_range(-10.5, 10.5), rng.randf_range(-8.8, 8.8)))
	var limit: int = field.points.size()
	var positions: PackedVector2Array = field.points
	var remaining: PackedByteArray = field.alive
	var indexed_ms: Array[float] = []
	var scanned_ms: Array[float] = []
	var equivalent := true
	for point in queries:
		var start := Time.get_ticks_usec()
		var from_grid: PackedInt32Array = field.nearby(point, 1.06, limit)
		indexed_ms.append((Time.get_ticks_usec() - start) / 1000.0)
		start = Time.get_ticks_usec()
		var from_scan := PackedInt32Array()
		for id in limit:
			if remaining[id] and point.distance_squared_to(positions[id]) <= 1.06 * 1.06:
				from_scan.append(id)
		scanned_ms.append((Time.get_ticks_usec() - start) / 1000.0)
		from_grid.sort()
		equivalent = equivalent and from_grid == from_scan
	indexed_ms.sort()
	scanned_ms.sort()
	var stacked_ids := 0
	for column: PackedInt32Array in field.stack_columns.values():
		stacked_ids += column.size()
	return {"queries": queries.size(), "equivalent": equivalent, "grid_p95_ms": metric(indexed_ms, 0.95),
		"scan_p95_ms": metric(scanned_ms, 0.95), "chunks": field.bins.size(),
		"packed_state_bytes": limit * 25 + stacked_ids * 4}


# Packed-paper campaign trial, started with --packed-trial and a separate --save-dir.
# The legacy masks and the packed bitset are asserted independently at every milestone.

func packed_mark(name: String) -> void:
	if not marks.has("pacing"):
		marks.pacing = []
	marks.pacing.append({"milestone": name, "game_s": snappedf(game.elapsed, 0.01),
		"wall_ms": Time.get_ticks_msec() - initial_time, "packed_live": game.ledger.packed.live_count,
		"legacy_left": [game.ledger.fields[0].left, game.ledger.fields[1].left], "cash": game.ledger.cash,
		"packed_carry": game.ledger.packed_carry})

func same_snapshot(previous: Dictionary, label: String) -> bool:
	var current: Dictionary = JSON.parse_string(JSON.stringify(summary()))
	for key in previous:
		if not expect(current.get(key) == previous[key], "%s preserves %s" % [label, key]):
			return false
	return true

func look_toward(target: Vector3) -> void:
	var ray: Vector3 = game.camera.global_position.direction_to(target)
	look(atan2(-ray.x, -ray.z), asin(ray.y))

func packed_row_left(z: int, columns: Vector2i) -> int:
	var count := 0
	for x in range(columns.x, columns.y):
		count += game.ledger.packed.depth_at(Vector2i(x, z))
	return count

func packed_row_target(z: int, columns: Vector2i) -> Variant:
	# The face of the tallest live column in the row, as the focused campaign case aims it.
	var pile = game.ledger.packed
	var best := -1
	for x in range(columns.x, columns.y):
		var cell: int = pile.cell_index(Vector2i(x, z))
		if pile.depth(cell) > 0 and (best < 0 or pile.depth(cell) > pile.depth(best)):
			best = cell
	if best < 0:
		return null
	return pile.cell_corner(best) + Vector3(0.125, pile.height(best) * 0.58, Pile.CELL_SIZE - 0.012)

## Cuts rows `first_z` down to `last_z` of the given columns with held LMB from the real camera.
## Each row is approached on foot through the part already cut.
func sweep_packed_rows(first_z: int, last_z: int, columns: Vector2i, clip_after := -1) -> Dictionary:
	var pile = game.ledger.packed
	var at := get_viewport().get_visible_rect().size * 0.5
	var result := {"pulses": 0, "taken": 0, "clip": false, "stuck": ""}
	var live_before: int = pile.live_count
	for z in range(first_z, last_z - 1, -1):
		if packed_row_left(z, columns) == 0:
			continue
		var face_z: float = pile.cell_corner(pile.cell_index(Vector2i(columns.x, z))).z + Pile.CELL_SIZE
		var stand := Vector2((columns.x + columns.y) * 0.5 * Pile.CELL_SIZE + Pile.ROOM_ORIGIN.x, face_z + 0.85)
		if not await walk(stand, 0.12):
			result.stuck = "could not reach row %d stance %s from %s" % [z, stand, position2()]
			break
		var idle := 0
		while packed_row_left(z, columns) > 0 and idle <= 3:
			if game.ledger.bag_full():
				result.stuck = "bag filled during the cut"
				break
			var target: Variant = packed_row_target(z, columns)
			look_toward(target)
			await ticks(1)
			if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				button_event(true, at)
			var before: int = pile.live_count
			for _i in ceili(30.0 * 3.0 / Engine.time_scale):
				if pile.live_count != before:
					break
				await get_tree().physics_frame
			if pile.live_count == before:
				idle += 1
				continue
			idle = 0
			result.pulses += 1
			if clip_after >= 0 and not result.clip and result.pulses >= clip_after:
				result.clip = await intake_clip(z, columns)
				if broken:
					break
		button_event(false, at)
		await ticks(1)
		if broken or not result.stuck.is_empty():
			break
		if packed_row_left(z, columns) > 0:
			result.stuck = "row %d keeps %d IDs, aim %s, focus %s" % [z, packed_row_left(z, columns),
				game.floor_aim(), game.packed_focus(game.floor_aim()) != null]
			break
	button_event(false, at)
	result.taken = live_before - pile.live_count
	return result

func intake_clip(z: int, columns: Vector2i) -> bool:
	# Consecutive rendered frames while the held vacuum keeps pulling packed pieces into the intake.
	# Frames are kept in memory and written afterwards so encoding does not stretch the clip.
	var counts: Array[int] = []
	var images: Array[Image] = []
	var started := Time.get_ticks_usec()
	for frame in 12:
		# Keep the nozzle on live paper: the clip's row may empty, so follow the next live row inward.
		var target: Variant = null
		for row in range(z, PACKED_CUT.position.y - 1, -1):
			target = packed_row_target(row, columns)
			if target != null:
				break
		if target != null:
			look_toward(target)
		if rehearsal:
			await get_tree().process_frame
		else:
			await RenderingServer.frame_post_draw
			images.append(get_viewport().get_texture().get_image())
		var batch: MultiMesh = game.paper.packed_effects
		counts.append(batch.visible_instance_count if batch != null else 0)
	var span_ms := (Time.get_ticks_usec() - started) / 1000.0
	for frame in images.size():
		if images[frame] == null or images[frame].save_png(output_dir.path_join("p05-intake-%02d.png" % frame)) != OK:
			printerr("Screenshot write failed: intake ", frame)
	var with_flights := counts.filter(func(count: int) -> bool: return count > 0).size()
	marks.packed_intake_clip = {"frames": counts.size(), "visible_packed_flights": counts, "frames_with_flights": with_flights,
		"wall_span_ms": span_ms, "time_scale": Engine.time_scale, "first_frame": "p05-intake-00.png"}
	return expect(with_flights >= 9, "packed pieces visibly fly into the vacuum intake in most clip frames (%s)" % [counts])

func cut_mouth_shot(name: String) -> bool:
	# From the exact entry spawn, step along the corridor to the strip axis and look down the strip.
	# Every movement tick covers the same distance, so the stance is quantized to the same point.
	var step: float = 3.15 * Engine.time_scale / Engine.physics_ticks_per_second
	var target := roundi(3.0 / step)
	look(-PI / 2.0, -0.2)
	await ticks(2)
	for attempt in 60:
		var k := roundi(position2().x / step)
		if k == target:
			break
		var code := KEY_W if k < target else KEY_S
		key_event(code, true)
		if absi(target - k) > 3:
			await ticks(maxi(1, absi(target - k) - 2))
		else:
			await get_tree().physics_frame
		key_event(code, false)
		await ticks(2)
	var stance := position2()
	if not expect(roundi(stance.x / step) == target and absf(stance.x - target * step) < 0.0005 \
			and absf(stance.y - game.SPAWN_Z[1]) < 0.0005, "quantized stance at the strip mouth (%s)" % stance):
		return false
	look(0.0, -0.2)
	await ticks(3)
	await shot(name)
	marks[name] = {"position": [stance.x, stance.y], "yaw_pitch": [game.ledger.yaw, game.ledger.pitch],
		"packed_live": game.ledger.packed.live_count}
	return true

func doorway_shots(prefix_wide: String, prefix_cut: String) -> bool:
	# Both sets start from the exact entry spawn pose, so before and after frames match.
	if not expect(position2() == Vector2(0.0, game.SPAWN_Z[1]) and is_equal_approx(game.ledger.yaw, 0.0),
			"doorway capture from the entry spawn pose (%s)" % position2()):
		return false
	look(0.0, -0.08)
	await ticks(3)
	await shot(prefix_wide)
	var wide := [game.ledger.yaw, game.ledger.pitch]
	look(PACKED_CUT_YAW, -0.14)
	await ticks(3)
	await shot(prefix_cut)
	marks[prefix_cut] = {"position": [position2().x, position2().y], "wide_yaw_pitch": wide,
		"cut_yaw_pitch": [game.ledger.yaw, game.ledger.pitch], "packed_live": game.ledger.packed.live_count}
	return true

func packed_route() -> void:
	var ledger = game.ledger
	if not expect(game.mode == "title" and ledger.revision == 0 and ledger.packed != null \
			and ledger.packed.initial_count == Ledger.PACKED_COUNT and ledger.save_dir.get_file() == Ledger.PACKED_TRIAL_DIR,
			"fresh 50k packed trial in its own isolated save"):
		return
	await shot("p00-title")
	if not await select_campaign(false):
		return
	if not expect(await wait_until(func(): return game.mode == "play", 95), "start returns to gameplay"):
		return
	if not expect(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "automated gameplay leaves the pointer free"):
		return
	packed_mark("start")
	var lobby = ledger.fields[0]
	if not await clear_range(0, lobby.points.size(), func(): return ledger.cash + ledger.pending >= Ledger.FIRST_TOOL_COST):
		return
	if not await unload():
		return
	await tap(KEY_B)
	await shot("p01-shop")
	if not await buy("vacuum"):
		return
	if not expect(ledger.level("vacuum") == 1 and ledger.cash == 0 and ledger.cadence() == 0.19, "exact first tool price earned and paid"):
		return
	packed_mark("first-tool")
	await tap(KEY_ESCAPE)
	if not await clear_range(0, lobby.points.size(), func(): return ledger.cash + ledger.pending >= 85):
		return
	if not await unload():
		return
	var radius: float = ledger.radius()
	if not await buy("width"):
		return
	if not expect(ledger.level("width") == 1 and ledger.radius() > radius, "width upgrade bought at the station"):
		return
	packed_mark("upgrade")
	await tap(KEY_ESCAPE)
	if not await clear_range(0, lobby.points.size(), func(): return ledger.gate_open()):
		return
	if not await unload():
		return
	packed_mark("gate-open")
	if not await enter_dance_floor():
		return
	if not expect(ledger.room == 1 and game.packed_view != null and game.bank_view == null, "the lobby gate opens the packed dance floor"):
		return
	var dance = ledger.fields[1]
	var pile = ledger.packed
	if not expect(dance.left == Field.DANCE and pile.live_count == Ledger.PACKED_COUNT \
			and game.packed_view.instanced_count() == Ledger.PACKED_COUNT, "all 50,000 packed and 1,380 legacy dance IDs on arrival"):
		return
	packed_mark("dance-arrival")
	var legacy_masks: Array = [lobby.alive.duplicate(), dance.alive.duplicate()]
	if not await doorway_shots("p02-doorway-wide-before", "p03-doorway-cut-before"):
		return
	if not await cut_mouth_shot("p03b-cut-mouth-before"):
		return
	if not expect(await walk(Vector2(3.0, 6.4), 0.12), "approach the packed bank through the entry corridor"):
		return
	look_toward(packed_row_target(PACKED_CUT.end.y - 1, Vector2i(PACKED_CUT.position.x, PACKED_CUT.end.x)))
	await ticks(3)
	if not expect(game.aim_indicator.visible and game.packed_focus(game.floor_aim()) != null, "the bank face is in reach and aimed"):
		return
	await shot("p04-bank-face")
	packed_mark("bank-approach")
	var wall_start := Time.get_ticks_msec()
	var game_start: float = game.elapsed
	var cut := await sweep_packed_rows(PACKED_CUT.end.y - 1, PACKED_CUT.position.y,
		Vector2i(PACKED_CUT.position.x, PACKED_CUT.end.x), 4)
	if broken:
		return
	var strip_left := 0
	for z in range(PACKED_CUT.position.y, PACKED_CUT.end.y):
		strip_left += packed_row_left(z, Vector2i(PACKED_CUT.position.x, PACKED_CUT.end.x))
	cut.game_s = snappedf(game.elapsed - game_start, 0.01)
	cut.wall_ms = Time.get_ticks_msec() - wall_start
	cut.strip_left = strip_left
	marks.packed_cut = cut
	if not expect(cut.stuck.is_empty() and strip_left == 0 and cut.clip, "1 x 3 m strip cut to bare floor by held LMB (%s)" % [cut]):
		return
	packed_mark("cut-complete")
	# Loose dance paper under the nozzle may come along. Each ID space must account for its own pickups.
	var legacy_taken := PackedInt32Array()
	for id in Field.DANCE:
		if legacy_masks[1][id] != dance.alive[id]:
			legacy_taken.append(id)
	cut.legacy_taken = legacy_taken.size()
	if not expect(lobby.alive == legacy_masks[0] and dance.left == Field.DANCE - legacy_taken.size() \
			and ledger.bag == legacy_taken.size() and ledger.pending == legacy_taken.size() * ledger.piece_value() \
			and ledger.packed_bag == cut.taken and pile.live_count == Ledger.PACKED_COUNT - cut.taken,
			"packed and legacy pickups during the cut are each accounted for in their own mask and bag"):
		return
	if not expect(await walk(Vector2(3.0, 3.0), 0.15) and position2().y < 5.5 - game.PLAYER_RADIUS, "walk into the cut on bare floor"):
		return
	look(PI, -0.22)
	await ticks(3)
	await shot("p06-inside-cut")
	look(-1.15, 0.18)
	await ticks(3)
	await shot("p07-cut-wall")
	if not expect(await walk(Vector2(0.0, game.SPAWN_Z[1]), 0.15) and game.near_door(), "return to the dance-floor door"):
		return
	await tap(KEY_E)
	if not expect(ledger.room == 0 and game.packed_view == null, "the door returns to the lobby"):
		return
	await frames(3)
	await tap(KEY_E)
	if not expect(ledger.room == 1 \
			and game.packed_view.instanced_count() == pile.live_count, "re-entry rebuilds the cut pile from the live mask"):
		return
	if not await doorway_shots("p08-doorway-wide-after", "p09-doorway-cut-after"):
		return
	if not await cut_mouth_shot("p09b-cut-mouth-after"):
		return
	var pieces: int = ledger.packed_bag
	var carry_before: int = ledger.packed_carry
	var cents: int = pieces + carry_before
	var cash: int = ledger.cash + ledger.pending
	if not await unload():
		return
	@warning_ignore("integer_division")
	var paid: int = cents / Ledger.PACKED_CENTS_PER_DOLLAR
	if not expect(ledger.cash == cash + paid and ledger.packed_carry == cents % Ledger.PACKED_CENTS_PER_DOLLAR,
			"packed unload pays whole dollars and keeps the fractional credit"):
		return
	await shot("p10-unload-paid")
	await tap(KEY_E)
	await ticks(ceili(45.0 * 3.0 / Engine.time_scale))
	if not expect(ledger.cash == cash + paid and ledger.packed_carry == cents % Ledger.PACKED_CENTS_PER_DOLLAR \
			and ledger.unload_elapsed < 0.0, "a second E cannot pay the same bag again"):
		return
	var saved: Dictionary = ledger.latest()
	if not expect(saved.get("cash") == ledger.cash and saved.get("packed_carry") == ledger.packed_carry \
			and saved.get("packed_bag") == 0, "the paid unload and its carry are checkpointed"):
		return
	marks.packed_unload = {"pieces": pieces, "carry_before": carry_before, "dollars_paid": paid, "carry_after": ledger.packed_carry, "cash_after": ledger.cash}
	packed_mark("unload-paid")
	await tap(KEY_ESCAPE)
	if not expect(game.mode == "pause", "pause checkpoints the paid shift"):
		return
	marks.finished_ms_wall = Time.get_ticks_msec() - initial_time
	marks.time_scale = Engine.time_scale

func packed_reopen() -> void:
	var ledger = game.ledger
	var prior: Variant = JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join("packed-fresh-result.json")))
	if not expect(prior is Dictionary and game.mode == "title" and ledger.revision > 0 and ledger.packed != null \
			and ledger.room == 1 and game.packed_view != null, "returning title loads the saved packed trial"):
		return
	if not same_snapshot(prior.snapshot, "packed reopen"):
		return
	if not expect(game.packed_view.instanced_count() == ledger.packed.live_count \
			and ledger.packed.live_count < Ledger.PACKED_COUNT, "reopen redraws exactly the saved live packed set"):
		return
	if not await select_campaign(true):
		return
	if not expect(await wait_until(func(): return game.mode == "play", 95), "resume the saved shift"):
		return
	await shot("p11-reopened")
	packed_mark("reopen")
	var cash: int = ledger.cash
	var carry: int = ledger.packed_carry
	if not expect(await station(), "reach the station after reopening"):
		return
	await tap(KEY_E)
	await ticks(ceili(45.0 * 3.0 / Engine.time_scale))
	if not expect(ledger.cash == cash and ledger.packed_carry == carry and ledger.bag_units() == 0, "the reopened shift cannot pay the earlier bag again"):
		return
	var packed_mask := packed_sha()
	var packed_live: int = ledger.packed.live_count
	var dance = ledger.fields[1]
	if not await clear_range(dance.relic_begin, dance.pile_begin, func(): return ledger.relic):
		return
	packed_mark("relic")
	if not expect(game.venue.relic_display.visible and await station(), "relic appears at the cleanup station"):
		return
	var display_offset: Vector3 = game.venue.relic_display.global_position + Vector3(0, 0.55, 0) - game.camera.global_position
	look(atan2(-display_offset.x, -display_offset.z), atan2(display_offset.y, Vector2(display_offset.x, display_offset.z).length()))
	await ticks(3)
	await shot("p12-relic")
	if not await clear_range(dance.remote_begin, dance.relic_begin, func(): return ledger.remote):
		return
	packed_mark("remote")
	if not await clear_range(0, dance.pile_begin, func(): return dance.lane_obstructions() == 0, true):
		return
	packed_mark("runway-clear")
	if not expect(await walk(Field.FAN_PILE + Vector2(-0.7, 0.8)), "approach the stage fan"):
		return
	look(0.28, -0.32)
	await ticks(3)
	await shot("p13-fan-before")
	await tap(KEY_E)
	if not expect(game.fan_time > 0.0, "normal E interaction starts the stage fan"):
		return
	look(1.24, -0.30)
	await ticks(16)
	await shot("p14-fan-moving")
	if not expect(await wait_until(func(): return ledger.fan, 160) and ledger.lane_left() == Field.PILE, "the fan moves every pile ID into the lane"):
		return
	packed_mark("fan")
	if not await frame_lane():
		return
	await shot("p15-fan-lane")
	if not await clear_range(dance.pile_begin, dance.points.size(), func(): return ledger.ending):
		return
	if not expect(ledger.lane_left() == 0 and ledger.ending and not ledger.cleared[1], "the original lane sweep ends the shift"):
		return
	if not expect(packed_sha() == packed_mask and ledger.packed.live_count == packed_live and packed_live > 0,
			"the ending is independent of the %d packed pieces left" % packed_live):
		return
	packed_mark("ending")
	await shot("p16-ending")
	if not await frame_lane():
		return
	await shot("p17-lane-clean")
	if not await unload():
		return
	await tap(KEY_ESCAPE)
	var saved: Dictionary = ledger.latest()
	if not expect(saved.get("ending") == true and saved.get("fan") == true and saved.get("cleared") == [false, false] \
			and Marshalls.raw_to_base64(ledger.packed.spent_mask()) == saved.get("packed_spent"), "the ending is saved with the packed remainder"):
		return
	marks.finished_ms_wall = Time.get_ticks_msec() - initial_time
	marks.time_scale = Engine.time_scale

func packed_ending_reopen() -> void:
	var ledger = game.ledger
	var prior: Variant = JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join("packed-reopen-result.json")))
	if not expect(prior is Dictionary and game.mode == "title" and ledger.ending and ledger.packed != null, "saved ending loads"):
		return
	if not same_snapshot(prior.snapshot, "ending reopen"):
		return
	if not await select_campaign(true):
		return
	if not expect(game.mode == "play" and ledger.ending and ledger.relic and ledger.fan and ledger.lane_left() == 0 \
			and not ledger.cleared[1] and game.packed_view.instanced_count() == ledger.packed.live_count, "resume the completed shift with its packed remainder"):
		return
	if not await frame_lane():
		return
	await shot("p18-ending-reopened")
	packed_mark("ending-reopen")

func packed_staged_clear() -> void:
	var ledger = game.ledger
	if not expect(game.mode == "title" and ledger.revision == 0 and ledger.packed != null, "staged scenario starts from its own fresh trial save"):
		return
	# STAGED DATA. Normal gameplay cannot reach this state quickly: 50,000 pieces would need hours of
	# sweeping. The driver stages and saves the ledger before Resume. Only the last 2 x 4 columns of
	# the cut strip stay live. Everything after Resume uses normal input.
	var pile = ledger.packed
	var mask: PackedByteArray = pile.spent_mask()
	mask.fill(255)
	var kept := 0
	var cells: Array[int] = []
	for z in range(PACKED_CUT.end.y - 2, PACKED_CUT.end.y):
		for x in range(PACKED_CUT.position.x, PACKED_CUT.end.x):
			var cell: int = pile.cell_index(Vector2i(x, z))
			cells.append(cell)
			for layer in pile.initial_depth(cell):
				var id: int = pile.first_id(cell) + layer
				mask[id >> 3] &= ~(1 << (id & 7))
				kept += 1
	if not expect(kept > 0 and pile.restore(mask) and pile.live_count == kept, "staged mask keeps %d packed IDs" % kept):
		return
	ledger.levels = {"vacuum": 1, "width": 1}
	ledger.relic = true
	ledger.remote = true
	ledger.fan_on()
	ledger.ending = true
	ledger.fields[0].remove(PackedInt32Array(range(Field.LOBBY)), Field.LOBBY)
	ledger.fields[1].remove(PackedInt32Array(range(Field.DANCE)), Field.DANCE)
	ledger.cleared = [true, false]
	ledger.packed_carry = (pile.initial_count - pile.live_count) % Ledger.PACKED_CENTS_PER_DOLLAR
	ledger.room = 1
	ledger.position = Vector3(3.0, 0.0, 6.6)
	ledger.yaw = 0.0
	ledger.pitch = -0.3
	game.entered_dance = true
	game.sound.set_room(1)
	game.room_music.set_room(1)
	game.make_venue()
	game.update_pose()
	marks.staged = {"staged": true, "kept_packed_ids": kept, "kept_cells": cells,
		"description": "Driver-written near-clear state: legacy IDs removed, fan run, ending set, %d packed IDs left in the front 2 x 4 columns of the cut strip" % kept}
	if not expect(game.packed_view != null and game.packed_view.instanced_count() == kept and ledger.fields[1].left == 0,
			"staged view draws exactly the remaining packed IDs"):
		return
	if not expect(ledger.save_game(), "stage isolated near-clear checkpoint for Resume Game"):
		return
	game.draw_ui()
	await frames(3)
	if not await select_campaign(true):
		return
	if not expect(await wait_until(func(): return game.mode == "play", 95), "staged shift starts"):
		return
	await shot("s01-staged-near-clear")
	var cash: int = ledger.cash
	var sweep := await sweep_packed_rows(PACKED_CUT.end.y - 1, PACKED_CUT.end.y - 2, Vector2i(PACKED_CUT.position.x, PACKED_CUT.end.x))
	marks.staged_sweep = sweep
	if broken:
		return
	if not expect(sweep.stuck.is_empty() and pile.live_count == 0, "held LMB takes the last packed IDs (%s)" % [sweep]):
		return
	if not expect(ledger.cleared[1] and ledger.cash == cash + 350, "the last packed ID unlocks the dance full clear and $350 once"):
		return
	await shot("s02-staged-cleared")
	var saved: Dictionary = ledger.latest()
	if not expect(saved.get("cleared") == [true, true] and saved.get("cash") == ledger.cash, "the full clear is saved"):
		return
	packed_mark("staged-full-clear")
