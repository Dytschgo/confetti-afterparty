extends Node

const Field = preload("res://game/paper_field.gd")
const Ledger = preload("res://game/ledger.gd")

var game
var output_dir := ""
var held := {}
var broken := false
var last_mouse := Vector2.ZERO
var marks := {}
var initial_time := 0

func run(root, walkthrough: String, phase: String, perf_file: String) -> void:
	game = root
	initial_time = Time.get_ticks_msec()
	if DisplayServer.get_name() == "headless":
		fail("The graphical driver needs a Windows desktop session")
		return
	if not perf_file.is_empty():
		await benchmark(perf_file)
		return
	output_dir = walkthrough
	DirAccess.make_dir_recursive_absolute(output_dir)
	Engine.time_scale = 1.0 if "--real-time" in OS.get_cmdline_user_args() else 3.0
	await frames(5)
	match phase:
		"reopen":
			await reopened()
		"interrupt", "finish-unload", "paid-reopen":
			await reopen_unload(phase)
		_:
			await walkthrough_route(phase == "lobby")
	if not broken:
		write_json(output_dir.path_join(phase + "-result.json"), {"status": "pass", "milestones": marks, "snapshot": summary()})
		print("Walkthrough passed: ", phase)
		if phase == "interrupt" or phase == "finish-unload":
			get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		else:
			get_tree().quit()

func fail(detail: String) -> void:
	if broken:
		return
	broken = true
	printerr("Walkthrough failure: ", detail)
	if not output_dir.is_empty():
		write_json(output_dir.path_join("failure.json"), {"reason": detail, "snapshot": summary()})
		if DisplayServer.get_name() != "headless":
			await shot("failure")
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

func key_event(code: int, down: bool) -> void:
	if bool(held.get(code, false)) == down:
		return
	held[code] = down
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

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
	Input.parse_input_event(event)

func mouse(at: Vector2, movement: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = movement
	Input.parse_input_event(event)

func click_button(id: String) -> bool:
	var button := game.ui.find_child(id, true, false) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled:
		fail("Missing or disabled menu button " + id)
		return false
	var local: Vector2 = button.get_global_rect().get_center()
	var at: Vector2 = button.get_global_transform().affine_inverse() * local
	at = button.get_global_transform_with_canvas() * at
	mouse(at, at - last_mouse)
	last_mouse = at
	await frames(2)
	button_event(true, at)
	await frames(2)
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
	look(atan2(-difference.x, -difference.y), -atan2(game.camera.global_position.y, difference.length()))

func position2() -> Vector2:
	return game.flat(game.ledger.position)

func walk(point: Vector2, tolerance := 0.21) -> bool:
	var start := position2()
	if not crosses_station(start, point):
		return await stride(point, tolerance)
	var center: Vector2 = game.venue.station() + Vector2(0.0, 0.22)
	var corners: Array[Vector2] = [center + Vector2(-1.48, -0.90), center + Vector2(1.48, -0.90),
		center + Vector2(-1.48, 0.90), center + Vector2(1.48, 0.90)]
	var route: Array[Vector2] = []
	var shortest := INF
	for entry in corners:
		if crosses_station(start, entry):
			continue
		for exit_corner in corners:
			if crosses_station(entry, exit_corner) or crosses_station(exit_corner, point):
				continue
			var length := start.distance_to(entry) + entry.distance_to(exit_corner) + exit_corner.distance_to(point)
			if length < shortest:
				route = [entry, exit_corner]
				shortest = length
	if route.is_empty():
		return false
	for waypoint in route:
		if not await stride(waypoint, 0.13):
			return false
	return await stride(point, tolerance)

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
	if distance < 0.37 or distance > (3.55 if game.ledger.level("vacuum") else 2.50):
		var width := 11.6 if game.ledger.room == 1 else 8.2
		var depth := 9.8 if game.ledger.room == 1 else 9.15
		var stand := point + Vector2(0.0, 1.36)
		if absf(stand.y) > depth:
			stand = point - Vector2(0.0, 1.36)
		stand = stand.clamp(Vector2(-width, -depth), Vector2(width, depth))
		var station: Vector2 = game.venue.station()
		if stand.distance_to(station) < 1.22:
			stand = Vector2(station.x + 1.46, station.y - 0.81)
		if not await walk(stand):
			return false
	aim(point)
	await ticks(2)
	var field = game.ledger.fields[game.ledger.room]
	var left: int = field.left
	var at := get_viewport().get_visible_rect().size * 0.5
	button_event(true, at)
	var collected := await wait_until(func(): return field.left < left, 55)
	button_event(false, at)
	return collected

func crosses_station(start: Vector2, target: Vector2) -> bool:
	var station: Vector2 = game.venue.station() + Vector2(0.0, 0.22)
	var box := Rect2(station - Vector2(1.13, 0.48), Vector2(2.26, 0.96))
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in corners.size():
		if Geometry2D.segment_intersects_segment(start, target, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false

func station() -> bool:
	var p: Vector2 = game.venue.station()
	if game.near_station():
		return true
	return await walk(p + Vector2(0.0, -1.31), 0.25)

func unload() -> bool:
	if game.ledger.bag == 0:
		return true
	if not await station():
		fail("Could not reach the cleanup station")
		return false
	var cash: int = game.ledger.cash
	var pending: int = game.ledger.pending
	await tap(KEY_E)
	if not await wait_until(func(): return game.ledger.bag == 0, 115):
		fail("Unloading timed out")
		return false
	return expect(game.ledger.cash == cash + pending and game.ledger.pending == 0, "Unloading must pay the displayed pending amount exactly once")

func clear_range(first: int, end: int, stop: Callable, lane_only := false) -> bool:
	var field = game.ledger.fields[game.ledger.room]
	var failures := 0
	for iteration in 2200:
		if stop.call():
			return true
		if game.ledger.bag >= game.ledger.capacity():
			if not await unload():
				return false
		var best := -1
		var best_dist := INF
		var here := position2()
		for id in range(first, end):
			if not field.alive[id]:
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
				return expect(false, "Could not collect paper ID %d at %s from %s" % [best, field.points[best], here])
	return expect(stop.call(), "Cleaning route stopped before target")

func buy(id: String) -> bool:
	if not await station():
		return false
	if game.mode != "shop":
		await tap(KEY_B)
	return await click_button("Upgrade_" + id)

func walkthrough_route(lobby_only: bool) -> void:
	if not expect(game.mode == "title" and game.ledger.revision == 0, "fresh title and isolated save"):
		return
	await shot("00-title")
	if not await click_button("StartButton"):
		return
	if not expect(await wait_until(func(): return game.mode == "play" and not game.photo_busy, 95), "start returns captured gameplay"):
		return
	if not expect(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "gameplay captures mouse"):
		return
	await shot("01-lobby-before")
	await tap(KEY_ESCAPE)
	if not expect(game.mode == "pause" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "pause releases mouse"):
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
	if not expect(game.mode == "play" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "resume recaptures mouse"):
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
	if not await clear_range(0, lobby.points.size(), func(): return game.ledger.gate_open()):
		return
	marks.gate_open = true
	var banked: int = game.ledger.cash + game.ledger.pending
	var bonus_paper: int = lobby.left * game.ledger.piece_value()
	if not await clear_range(0, lobby.points.size(), func(): return lobby.left == 0):
		return
	if not expect(game.ledger.cash + game.ledger.pending == banked + bonus_paper + 150, "full-clear reward precisely $150 once"):
		return
	if not expect(await wait_until(func(): return not game.photo_busy, 90), "full-clear photo completes"):
		return
	if not expect(game.ledger.cleared[0] and FileAccess.file_exists(game.photo_path(0, "before")) and FileAccess.file_exists(game.photo_path(0, "after")), "full-clear badge and both photos"):
		return
	if not await unload():
		return
	await tap(KEY_P)
	await shot("03-lobby-photos")
	await tap(KEY_ESCAPE)
	if not expect(game.mode == "play" and await walk(game.venue.door()), "reach lobby exit"):
		return
	await tap(KEY_E)
	if not expect(game.ledger.room == 1 and await wait_until(func(): return not game.photo_busy, 100), "cross room gate through normal interaction"):
		return
	await shot("04-dance-before")
	var dance = game.ledger.fields[1]
	if not await clear_range(dance.relic_begin, dance.pile_begin, func(): return game.ledger.relic):
		return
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
	if not expect(game.fan_time > 0.0, "normal E interaction starts stage fan"):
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
	if not expect(game.ledger.lane_left() == 0 and game.mode == "ending", "sweep lane to ending"):
		return
	await shot("09-ending")
	if not await click_button("ResumeButton"):
		return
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
	if not await click_button("StartButton"):
		return
	if not expect(game.mode == "play" and game.ledger.ending and game.ledger.relic, "resume cleared fan lane with relic"):
		return
	if not expect(game.ledger.cleared[0] and valid_photo(0, "before") and valid_photo(0, "after"), "both lobby photos decode after restart"):
		return
	await shot("11-reopened")

func valid_photo(index: int, label: String) -> bool:
	var path: String = game.photo_path(index, label)
	if not FileAccess.file_exists(path):
		return false
	var photo := Image.load_from_file(path)
	return photo != null and photo.get_size() == Vector2i(960, 540)

func reopen_unload(phase: String) -> void:
	if phase == "interrupt":
		if not expect(game.ledger.revision == 0, "unload route uses a second fresh save"):
			return
		if not await click_button("StartButton"):
			return
		if not expect(await wait_until(func(): return not game.photo_busy, 90), "initial photo completes"):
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
	if not await click_button("StartButton"):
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
	return {"cash": game.ledger.cash, "bag": game.ledger.bag, "pending": game.ledger.pending, "room": game.ledger.room,
		"relic": game.ledger.relic, "remote": game.ledger.remote, "fan": game.ledger.fan, "lane_left": game.ledger.lane_left(),
		"remaining": [game.ledger.fields[0].left, game.ledger.fields[1].left], "ending": game.ledger.ending,
		"room_cleared": game.ledger.cleared,
		"mask_sha256": [Marshalls.raw_to_base64(game.ledger.fields[0].alive).sha256_text(), Marshalls.raw_to_base64(game.ledger.fields[1].alive).sha256_text()],
		"vacuum": game.ledger.level("vacuum"), "width": game.ledger.level("width")}

func shot(name: String) -> void:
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
	var adapter := RenderingServer.get_video_adapter_name()
	var process_start := Time.get_ticks_usec()
	var boot_ms: int = game.first_ready_ms
	var viewport_size := DisplayServer.window_get_size()
	await RenderingServer.frame_post_draw
	var first_draw_ms := Time.get_ticks_msec()
	await frames(90)
	if game.ledger.settings.low_graphics:
		output_dir = path.get_base_dir()
		await shot("low-graphics-floor")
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
	if not expect(game.ledger.fan and game.ledger.bag == 0 and game.ledger.cash > 0, "benchmark must exercise fan and paid unload"):
		return
	var index_results := benchmark_index(field)
	if not expect(index_results.equivalent, "indexed search must exactly match naive scan"):
		return
	write_json(path, {"adapter": adapter, "renderer": "gl_compatibility", "width": viewport_size.x,
		"height": viewport_size.y, "pieces": initial_pieces, "low": game.ledger.settings.low_graphics,
		"room_meters": [Field.STRESS_WIDTH, Field.STRESS_DEPTH] if initial_pieces > Field.DANCE else [25, 22],
		"load_ms_engine_clock": boot_ms, "first_driver_usec": process_start, "seed": game.ledger.seed_value,
		"first_draw_ms_engine_clock": first_draw_ms,
		"workloads": stats, "spatial_query": index_results})
	print("Benchmark complete: ", initial_pieces, " pieces")
	get_tree().quit()

func benchmark_index(field) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = game.ledger.seed_value
	var queries: Array[Vector2] = []
	for i in 90:
		var half_width := 36.0 if i >= 45 and field.points.size() > Field.DANCE else 10.5
		var half_depth := 32.0 if i >= 45 and field.points.size() > Field.DANCE else 8.8
		queries.append(Vector2(rng.randf_range(-half_width, half_width), rng.randf_range(-half_depth, half_depth)))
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
	return {"queries": queries.size(), "equivalent": equivalent, "grid_p95_ms": metric(indexed_ms, 0.95),
		"scan_p95_ms": metric(scanned_ms, 0.95), "chunks": field.bins.size(),
		"packed_state_bytes": limit * 21}

