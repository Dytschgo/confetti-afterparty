extends Node3D

const Ledger = preload("res://game/ledger.gd")
const Venue = preload("res://game/venue.gd")
const PaperView = preload("res://game/paper_view.gd")
const Field = preload("res://game/paper_field.gd")
const Sounds = preload("res://game/sounds.gd")
const Interface = preload("res://ui/interface.gd")
const ROOMS := ["Hotel Lobby", "The After Hours"]
const MOUSE_SCALE := 0.0023
const SPAWN_Z := [6.7, 7.9]

var ledger := Ledger.new()
var venue: Node3D
var paper: Node3D
var camera := Camera3D.new()
var spotlight := SpotLight3D.new()
var rig := Node3D.new()
var hand: Node3D
var vacuum: Node3D
var ui: CanvasLayer
var sound := Sounds.new()
var mode := "title"
var back_mode := "pause"
var notice := ""
var notice_time := 0.0
var collect_wait := 0.0
var fan_time := 0.0
var ui_timer := 0.0
var save_timer := 0.0
var dirty := false
var photo_busy := false
var photo_room := 0
var elapsed := 0.0
var feet := 0.0
var motion := Vector2.ZERO
var aim_indicator: MeshInstance3D
var started := false
var bench := false
var first_ready_ms := 0
var portraits := {}

func _ready() -> void:
	get_tree().auto_accept_quit = false
	var seed_value := 4819
	var save_dir := OS.get_user_data_dir().path_join("shift-v2")
	var stress := 0
	var walk_path := ""
	var phase := "fresh"
	var perf_path := ""
	var low_run := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			seed_value = int(argument.trim_prefix("--seed="))
		elif argument.begins_with("--save-dir="):
			save_dir = argument.trim_prefix("--save-dir=")
		elif argument.begins_with("--walk="):
			walk_path = argument.trim_prefix("--walk=")
		elif argument.begins_with("--phase="):
			phase = argument.trim_prefix("--phase=")
		elif argument.begins_with("--perf="):
			perf_path = argument.trim_prefix("--perf=")
		elif argument.begins_with("--stress="):
			var requested := int(argument.trim_prefix("--stress="))
			stress = clampi(requested, Field.DANCE, 100000) if requested > 0 else 0
		elif argument == "--low":
			low_run = true
	bench = not perf_path.is_empty()
	ledger.setup(seed_value, "" if bench else save_dir, stress)
	if bench:
		ledger.room = 1
		ledger.position = Vector3(0, 0, 5.5)
		ledger.levels = {"vacuum": 1, "width": 2, "capacity": 3}
		ledger.remote = true
		ledger.settings.low_graphics = low_run
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#183134")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#f5e0c9")
	environment.ambient_light_energy = 0.58
	world.environment = environment
	add_child(world)
	add_child(rig)
	rig.add_child(camera)
	camera.fov = 77.0
	camera.near = 0.05
	camera.current = true
	camera.add_child(spotlight)
	spotlight.light_color = Color("#ffefd2")
	spotlight.light_energy = 0.34
	spotlight.spot_range = 7.0
	spotlight.spot_angle = 54
	ui = Interface.new()
	add_child(ui)
	ui.connect("action", _menu_action)
	add_child(sound)
	sound.set_level(ledger.settings.volume)
	make_venue()
	build_tools()
	update_pose()
	set_mode("play" if bench else "title")
	first_ready_ms = Time.get_ticks_msec()
	if bench or not walk_path.is_empty():
		var script := load("res://verify/driver.gd") as Script
		if not script or not script.can_instantiate():
			push_error("Could not initialize graphical verifier")
			get_tree().quit(2)
			return
		var tester = script.new()
		add_child(tester)
		tester.call_deferred("run", self, walk_path, phase, perf_path)

func make_venue() -> void:
	if is_instance_valid(venue):
		remove_child(venue)
		venue.queue_free()
	venue = Venue.new()
	add_child(venue)
	venue.build(ledger.room, bench and ledger.fields[1].points.size() > Field.DANCE)
	var mark := TorusMesh.new()
	mark.inner_radius = 0.075
	mark.outer_radius = 0.092
	mark.rings = 16
	mark.ring_segments = 8
	aim_indicator = MeshInstance3D.new()
	aim_indicator.mesh = mark
	aim_indicator.material_override = venue.material(Venue.CYAN, true)
	venue.add_child(aim_indicator)
	rebuild_paper()
	venue.relic_display.visible = ledger.relic
	update_signs()
	apply_graphics()

func rebuild_paper() -> void:
	if is_instance_valid(paper):
		remove_child(paper)
		paper.queue_free()
	paper = PaperView.new()
	add_child(paper)
	paper.setup(ledger.fields[ledger.room], ledger.settings.low_graphics)

func build_tools() -> void:
	hand = Node3D.new()
	camera.add_child(hand)
	var sleeve: MeshInstance3D = venue.box(Vector3(0.43, -0.40, -0.50), Vector3(0.19, 0.19, 0.51), Venue.TEAL, false, hand)
	sleeve.rotation = Vector3(-0.33, -0.23, -0.16)
	var glove: MeshInstance3D = venue.box(Vector3(0.35, -0.33, -0.76), Vector3(0.13, 0.14, 0.18), Venue.CREAM, false, hand)
	glove.rotation = sleeve.rotation
	for finger in 4:
		venue.box(Vector3(0.306 + finger * 0.029, -0.33, -0.88), Vector3(0.024, 0.065, 0.095 - absf(finger - 1.5) * 0.014), Venue.CREAM, false, hand)
	vacuum = Node3D.new()
	camera.add_child(vacuum)
	venue.box(Vector3(0.39, -0.37, -0.81), Vector3(0.29, 0.22, 0.43), Venue.INK, false, vacuum)
	venue.box(Vector3(0.38, -0.27, -0.82), Vector3(0.25, 0.11, 0.37), Venue.CREAM, false, vacuum).material_override = venue.painted(Venue.CREAM)
	for x in [0.278, 0.48]:
		venue.box(Vector3(x, -0.24, -0.82), Vector3(0.024, 0.075, 0.26), Venue.CORAL, false, vacuum)
	var hose: MeshInstance3D = venue.cylinder(Vector3(0.32, -0.40, -1.07), 0.047, 0.43, Venue.DARK, vacuum)
	hose.rotation.x = 1.62
	venue.box(Vector3(0.31, -0.45, -1.30), Vector3(0.42, 0.10, 0.21), Venue.TEAL, false, vacuum)
	venue.box(Vector3(0.31, -0.465, -1.405), Vector3(0.38, 0.043, 0.008), Venue.CREAM, false, vacuum)

func apply_graphics() -> void:
	var low_graphics := bool(ledger.settings.low_graphics)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if low_graphics else Viewport.MSAA_2X
	if is_instance_valid(paper):
		paper.low = low_graphics
	if is_instance_valid(venue.accent_lights):
		venue.accent_lights.visible = not low_graphics
	spotlight.visible = not low_graphics

func set_mode(next: String) -> void:
	mode = next
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mode == "play" and not bench else Input.MOUSE_MODE_VISIBLE
	draw_ui()

func _menu_action(name: String, value: Variant = null) -> void:
	match name:
		"start":
			started = true
			set_mode("play")
			ensure_room_photos()
		"resume":
			set_mode("play")
		"settings":
			back_mode = mode
			set_mode("settings")
		"back":
			back()
		"photos":
			back_mode = mode
			photo_room = ledger.room if ledger.cleared[ledger.room] else (1 if ledger.cleared[1] else 0)
			set_mode("photos")
		"shop":
			if near_station():
				set_mode("shop")
		"buy":
			if mode == "shop" and near_station() and ledger.buy(str(value)):
				sound.play_effect("buy")
				message("%s upgraded" % Ledger.UPGRADES[str(value)][0])
				checkpoint()
		"volume":
			ledger.settings.volume = clampf(float(value), 0.0, 1.0)
			sound.set_level(ledger.settings.volume)
			dirty = true
		"sensitivity":
			ledger.settings.sensitivity = clampf(float(value), 0.25, 2.0)
			dirty = true
		"low_graphics":
			ledger.settings.low_graphics = bool(value)
			apply_graphics()
			dirty = true
		"quit":
			close_game()

func back() -> void:
	match mode:
		"play":
			set_mode("pause")
			checkpoint()
		"settings", "photos":
			if dirty:
				checkpoint()
			set_mode(back_mode)
		"shop", "pause", "ending":
			set_mode("play")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				back()
				get_viewport().set_input_as_handled()
			KEY_E:
				if mode == "play":
					interact()
					get_viewport().set_input_as_handled()
			KEY_B:
				if mode == "play" and near_station():
					set_mode("shop")
					get_viewport().set_input_as_handled()
				elif mode == "shop":
					set_mode("play")
					get_viewport().set_input_as_handled()
			KEY_P:
				if mode == "play" and (ledger.cleared[0] or ledger.cleared[1]):
					_menu_action("photos")
	if event is InputEventMouseMotion and mode == "play" and not photo_busy:
		ledger.yaw = wrapf(ledger.yaw - event.relative.x * MOUSE_SCALE * ledger.settings.sensitivity, -PI, PI)
		ledger.pitch = clampf(ledger.pitch - event.relative.y * MOUSE_SCALE * ledger.settings.sensitivity, -1.51, 0.84)
		update_pose()

func _physics_process(delta: float) -> void:
	if mode != "play" or photo_busy:
		return
	var axis := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var speed := 4.8 if Input.is_physical_key_pressed(KEY_SHIFT) else 3.15
	motion = axis.limit_length() * speed
	var step := Vector3(motion.x, 0.0, motion.y).rotated(Vector3.UP, ledger.yaw) * delta
	var width := 11.82 if ledger.room == 1 else 8.5
	var depth := 10.18 if ledger.room == 1 else 9.40
	if step.length_squared() > 0.000001:
		var dest: Vector3 = ledger.position + step
		dest.x = clampf(dest.x, -width, width)
		dest.z = clampf(dest.z, -depth, depth)
		var station_center: Vector2 = venue.station() + Vector2(0.0, 0.22)
		if absf(dest.x - station_center.x) < 1.13 and absf(dest.z - station_center.y) < 0.48:
			dest = ledger.position
		ledger.position = dest
		feet += delta * 9.1
		dirty = true
	update_pose()
	if ledger.unload_elapsed >= 0.0:
		var amount := ledger.step_unload(delta, near_station())
		if amount > 0:
			sound.play_effect("money")
			message("+$%d • bag empty" % amount)
			checkpoint()
		elif ledger.unload_elapsed < 0.0:
			message("Unload cancelled. Your paper is still in the bag.")
	if fan_time > 0.0:
		fan_time -= delta
		if fan_time <= 0.0:
			finish_fan()
	var aimed := floor_aim()
	aim_indicator.visible = aimed != Vector2.INF and ledger.bag < ledger.capacity() and fan_time <= 0.0
	if aim_indicator.visible:
		aim_indicator.position = Vector3(aimed.x, 0.036, aimed.y)
		var scale_value := (2.7 if ledger.level("vacuum") else 0.89) + ledger.level("width") * 0.66
		aim_indicator.scale = Vector3(scale_value, 0.30, scale_value)
	collect_wait = maxf(0.0, collect_wait - delta)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and collect_wait <= 0.0 and aimed != Vector2.INF and fan_time <= 0.0:
		collect(aimed)

func _process(delta: float) -> void:
	if mode == "play" and not photo_busy:
		elapsed += delta
		paper.animate(delta)
		if is_instance_valid(venue.fan_rotor) and (fan_time > 0.0 or ledger.fan):
			venue.fan_rotor.rotate_z(delta * (15.0 if fan_time > 0.0 else 1.7))
		if is_instance_valid(venue.disco) and not ledger.settings.low_graphics:
			venue.disco.rotate_y(delta * 0.35)
	var unload_fraction := 1.0
	if ledger.unload_elapsed >= 0.0:
		unload_fraction = maxf(0.04, ledger.unload_elapsed / ledger.unload_duration)
	venue.station_light.scale.x = unload_fraction
	if not is_instance_valid(hand):
		return
	var equipped := ledger.level("vacuum") > 0
	hand.visible = mode == "play" and not equipped and not photo_busy
	vacuum.visible = mode == "play" and equipped and not photo_busy
	var use_motion := 0.036 * sin(elapsed * 31.0) if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0.0
	hand.position.y = use_motion - maxf(0, collect_wait - 0.43) * 0.49
	vacuum.position.y = use_motion * 0.21
	notice_time = maxf(0.0, notice_time - delta)
	ui_timer -= delta
	save_timer += delta
	if ui_timer <= 0.0:
		ui_timer = 0.085
		draw_ui()
	if dirty and save_timer >= 1.25 and started and not bench:
		checkpoint()

func update_pose() -> void:
	rig.position = ledger.position
	rig.rotation.y = ledger.yaw
	camera.position.y = 1.64 + sin(feet) * (0.024 if motion.length_squared() > 0.01 else 0.0)
	camera.rotation.x = ledger.pitch

func floor_aim() -> Vector2:
	var direction := -camera.global_basis.z
	if direction.y > -0.08:
		return Vector2.INF
	var distance := camera.global_position.y / -direction.y
	var p := camera.global_position + distance * direction
	var aim_range := 3.8 if ledger.level("vacuum") else 2.75
	if flat(camera.global_position).distance_to(flat(p)) > aim_range:
		return Vector2.INF
	return flat(p)

func flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

func near_station() -> bool:
	return flat(ledger.position).distance_to(venue.station()) < 2.05

func near_door() -> bool:
	return flat(ledger.position).distance_to(venue.door()) < 1.85

func collect(aimed: Vector2) -> void:
	if ledger.bag >= ledger.capacity():
		return
	var gate_before := ledger.gate_open()
	var field = ledger.fields[ledger.room]
	var ids := ledger.take(aimed)
	if ids.is_empty():
		return
	collect_wait = ledger.cadence()
	paper.picked(ids, flat(ledger.position))
	sound.play_effect("sweep" if ledger.level("vacuum") else "paper")
	if ledger.bag >= ledger.capacity():
		sound.play_effect("full")
		message("Bag full. Take $%d to the cleanup station." % ledger.pending)
	if not gate_before and ledger.gate_open():
		message("The After Hours is open. Use the doors at the far end.")
		sound.play_effect("buy")
		update_signs()
	if ledger.room == 1:
		if not ledger.relic and field.remaining(field.relic_begin, field.pile_begin) <= 7:
			ledger.relic = true
			venue.relic_display.show()
			message("Disco Skate found. Displayed at the station • +15 bag slots")
			sound.play_effect("buy")
		if not ledger.remote and field.remaining(field.remote_begin, field.relic_begin) <= 7:
			ledger.remote = true
			venue.remote_display.show()
			venue.lane_lights.show()
			message("Stage-fan remote found. Clear the runway between the cyan markers.")
			sound.play_effect("buy")
	var bonus := ledger.reward_clear()
	if bonus:
		message("Room 100%% clear • +$%d. Press P for photos." % bonus)
		capture_photo(ledger.room, "after")
	if ledger.room == 1 and ledger.fan and not ledger.ending and ledger.lane_left() == 0:
		ledger.ending = true
		message("The fan lane is clean. Shift complete.")
		sound.play_effect("buy")
		if not bench:
			set_mode("ending")
	checkpoint()

func interact() -> void:
	if near_station():
		if ledger.begin_unload():
			sound.play_effect("unload")
			message("Unloading… stay at the station.")
		return
	if near_door():
		if ledger.room == 1 or ledger.gate_open():
			change_room(1 - ledger.room)
		else:
			message("Clean %d pieces to open the dance floor." % ledger.gate_target())
		return
	if ledger.room == 1 and ledger.remote and not ledger.fan and fan_time <= 0.0 and flat(ledger.position).distance_to(Field.FAN_PILE) < 3.0:
		if ledger.fields[1].lane_obstructions() == 0:
			start_fan()
		else:
			message("Clear the marked runway before using the fan.")

func change_room(next_room: int) -> void:
	ledger.unload_elapsed = -1.0
	ledger.room = next_room
	var z: float = SPAWN_Z[next_room] if next_room == 1 else -7.8
	ledger.position = Vector3(0.0, 0.0, z)
	ledger.yaw = 0.0 if next_room == 1 else PI
	ledger.pitch = -0.24
	fan_time = 0.0
	make_venue()
	update_pose()
	ensure_room_photos()
	checkpoint()

func start_fan() -> void:
	fan_time = 2.8
	paper.gust()
	venue.lane_lights.show()
	sound.play_effect("fan")
	message("Stand clear. The fan is moving the pile into the marked lane.")
	update_signs()

func finish_fan() -> void:
	if ledger.fan_on():
		paper.settle_pile()
		update_signs()
		message("Sweep the marked lane to finish the shift.")
		checkpoint()

func update_signs() -> void:
	if ledger.room == 0:
		venue.gate_sign.text = "OPEN  /  DANCE FLOOR" if ledger.gate_open() else "CLEAN %d TO OPEN" % ledger.gate_target()
		venue.gate_panel.material_override = venue.material(Venue.CYAN if ledger.gate_open() else Venue.CORAL, true)
	else:
		venue.lane_lights.visible = ledger.remote or fan_time > 0.0
		venue.remote_display.visible = ledger.remote and not ledger.fan and fan_time <= 0.0
		venue.stage_status.text = "STAGE FAN  /  RUNNING" if ledger.fan or fan_time > 0.0 else "STAGE FAN"
	venue.relic_display.visible = ledger.relic

func message(text: String) -> void:
	notice = text
	notice_time = 5.2

func checkpoint() -> void:
	if bench:
		return
	save_timer = 0.0
	dirty = not ledger.save_game()
	if dirty:
		message("Save could not be written. Retrying at the next checkpoint.")

func close_game() -> void:
	if started or dirty:
		checkpoint()
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		close_game()

func objective_text() -> String:
	var count: int = ledger.fields[ledger.room].points.size() - ledger.fields[ledger.room].left
	if ledger.room == 0:
		if not ledger.level("vacuum"):
			return "Earn $%d for the Lobby Vac" % Ledger.FIRST_TOOL_COST
		if not ledger.gate_open():
			return "Clean %d / %d to open The After Hours" % [count, ledger.gate_target()]
		return "The After Hours is open • use the far doors"
	if ledger.ending:
		return "Fan lane clear • your shift is complete"
	if ledger.fan:
		return "Sweep the marked fan lane"
	if fan_time > 0.0:
		return "Watch the fan line up the paper"
	if ledger.remote:
		var left: int = ledger.fields[1].lane_obstructions()
		if left > 0:
			return "Clear the cyan runway • %d pieces left" % left
		return "Use the remote by the stage fan"
	if not ledger.relic:
		return "Sweep the paper by the left booths and stage steps"
	return "Clear around the stage steps to find the remote"

func context_text() -> String:
	if ledger.unload_elapsed >= 0.0:
		return "Unloading • stay in range"
	if near_station():
		return "E  Unload $%d    B  Supplies" % ledger.pending if ledger.bag else "B  Supplies"
	if near_door():
		return "E  Enter %s" % ROOMS[1 - ledger.room] if ledger.room == 1 or ledger.gate_open() else "Clean %d to open" % ledger.gate_target()
	if ledger.room == 1 and ledger.remote and not ledger.fan and flat(ledger.position).distance_to(Field.FAN_PILE) < 3.0:
		if ledger.fields[1].lane_obstructions() != 0:
			return "Clear the marked runway for the stage fan"
		return "E  Switch on stage fan" if fan_time <= 0.0 else "Fan starting…"
	if ledger.bag >= ledger.capacity():
		return "BAG FULL  •  Return to the CLEANUP STATION"
	if not ledger.level("vacuum"):
		return "Hold LMB on paper • WASD to move"
	return "Hold LMB and sweep the floor"

func view_state() -> Dictionary:
	var field = ledger.fields[ledger.room]
	return {"mode": mode, "room": ROOMS[ledger.room], "room_index": ledger.room,
		"bag": ledger.bag, "capacity": ledger.capacity(), "pending": ledger.pending, "cash": ledger.cash,
		"cleaned": field.points.size() - field.left, "total": field.points.size(), "gate_target": ledger.gate_target() if ledger.room == 0 else field.points.size(),
		"tool": "Lobby Vac" if ledger.level("vacuum") else "By hand",
		"prompt": context_text(), "objective": objective_text(), "notice": notice if notice_time > 0.0 else "",
		"unload_progress": ledger.unload_elapsed / ledger.unload_duration if ledger.unload_elapsed >= 0.0 else -1.0,
		"relic": ledger.relic, "remote": ledger.remote, "fan": ledger.fan, "lane_left": ledger.lane_left(),
		"volume": ledger.settings.volume, "sensitivity": ledger.settings.sensitivity, "low_graphics": ledger.settings.low_graphics,
		"has_save": ledger.revision > 0 and (ledger.bag > 0 or ledger.cash > 0 or ledger.level("vacuum") > 0 or ledger.room > 0),
		"before_photo": get_photo("before") if mode == "photos" else null,
		"after_photo": get_photo("after") if mode == "photos" else null, "upgrades": ledger.upgrade_rows()}

func draw_ui() -> void:
	if is_instance_valid(ui):
		ui.render(view_state())

func photo_path(index: int, name: String) -> String:
	return ledger.save_dir.path_join("room-%d-%s.png" % [index, name])

func get_photo(name: String) -> Texture2D:
	var file := photo_path(photo_room, name)
	if portraits.has(file):
		return portraits[file]
	if not FileAccess.file_exists(file):
		return null
	var image := Image.load_from_file(file)
	if image and not image.is_empty():
		portraits[file] = ImageTexture.create_from_image(image)
	return portraits.get(file)

func ensure_room_photos() -> void:
	if bench:
		return
	if ledger.cleared[ledger.room]:
		if not FileAccess.file_exists(photo_path(ledger.room, "after")):
			capture_photo(ledger.room, "after")
	elif not FileAccess.file_exists(photo_path(ledger.room, "before")):
		capture_photo(ledger.room, "before")

func capture_photo(index: int, name: String) -> void:
	if bench or photo_busy or DisplayServer.get_name() == "headless":
		return
	photo_busy = true
	capture_photo_deferred.call_deferred(index, name)

func capture_photo_deferred(index: int, name: String) -> void:
	var postcard := Camera3D.new()
	add_child(postcard)
	postcard.fov = 77.0
	postcard.position = Vector3(4.7, 3.1, 7.4)
	postcard.look_at(Vector3(-0.8, 0.0, -3.6))
	postcard.make_current()
	ui.hide()
	hand.hide()
	vacuum.hide()
	aim_indicator.hide()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var saved := false
	if image and not image.is_empty():
		image.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		var destination := photo_path(index, name)
		var staging := destination + ".writing"
		saved = image.save_png(staging) == OK and DirAccess.rename_absolute(staging, destination) == OK
		if saved:
			portraits.erase(destination)
	camera.make_current()
	postcard.queue_free()
	ui.show()
	photo_busy = false
	if not saved:
		message("Photo could not be saved. Re-enter the room to retry.")

