extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Main = preload("res://game/main.gd")
const Scene = preload("res://main.tscn")
const Ledger = preload("res://game/ledger.gd")
const Bank = preload("res://game/buried/campaign_bank.gd")
const Field = preload("res://game/paper_field.gd")
const View = preload("res://game/buried/bank_view.gd")
const DT := 1.0 / 60.0
const CASH := 177

var t := Fixture.new("campaign-runtime")
var game: Main
var trace := PackedInt32Array()
var pulses := 0
var ticks := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not t.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
			"staged route runs headless with Dummy audio"):
		t.finish(self)
		return
	var path := Fixture.arg("save-dir")
	if not t.check(not path.is_empty() and not FileAccess.file_exists(path.path_join("shift-1.save")),
			"isolated staged save directory starts empty"):
		t.finish(self)
		return
	root.size = Vector2i(1280, 720)
	var old_mask := stage_legacy(path)
	await start_scene()
	if not t.check(game.ledger.bank != null and game.bank_view != null, "the default main scene mounts the campaign bank"):
		t.finish(self)
		return
	t.check(game.ledger.room == 1 and game.ledger.revision == 1 and game.ledger.seed_value == 4819
		and game.ledger.bag == 1 and game.ledger.pending == 2 and game.ledger.cash == CASH
		and game.ledger.fields[1].alive == old_mask and at() == Bank.APPROACH,
		"version 2 save without recipe preserves inventory and relocates before play")
	var original_positions: PackedVector2Array = game.ledger.fields[1].points.duplicate()
	check_view("Normal")
	var crest := 0.0
	for cell in game.ledger.bank.cells():
		crest = maxf(crest, game.ledger.bank.height(cell))
	t.check(is_equal_approx(crest, 2.40), "the loaded scene has the 2.40 m crest")
	await tick(KEY_W, 36)
	t.check(at().y < Bank.APPROACH.y and at().y >= Bank.FOOTPRINT.end.y + Main.PLAYER_RADIUS
		and game.ledger.bank.can_stand_at(at(), Main.PLAYER_RADIUS), "standing movement stops outside the full-height face")
	await walk_to(Bank.APPROACH)

	look_at_target(game.camera.global_position + Vector3(0.0, tan(deg_to_rad(30.0)), -1.0))
	await tick()
	var hit := center_hit()
	if not t.check(hit != null and hit.normal == Vector3i.BACK and hit.position.y > game.camera.global_position.y
			and marker_clear(hit), "standing positive pitch aims the hand at the exposed high face"):
		await stop_scene()
		t.finish(self)
		return
	var picked_y := hit.position.y
	await pulse()
	t.check(trace == PackedInt32Array([hit.id]) and game.paper.flies.size() == 1
		and is_equal_approx(game.paper.flies[0].origin_height, picked_y)
		and game.tool_animation.pickup_time < game.tool_animation.PICKUP_DURATION,
		"hand pickup uses the hit ID and starts its flight and reach at the actual face")
	t.check(not hit.id in game.bank_view.sample_ids() and game.ledger.take_bank([hit]).is_empty(),
		"the accepted fold disappears immediately and the same hit cannot pay twice")
	var written := game.ledger.latest()
	t.check(written.get("bank_recipe") == Bank.RECIPE_VERSION and written.bag == 2 and written.pending == 4,
		"the first atomic pickup checkpoint records the bank recipe alongside held paper")

	await walk_to(Vector2(Bank.APPROACH.x, Bank.STATION_APRON.y))
	await walk_to(Bank.STATION_APRON)
	t.check(game.near_station(), "the station apron remains reachable from the bank approach")
	key(KEY_B)
	game._menu_action("buy", "vacuum")
	t.check(game.mode == "shop" and game.ledger.level("vacuum") == 1 and game.ledger.cash == CASH - Ledger.FIRST_TOOL_COST
		and game.cleaner_voice.pending_id == &"vacuum", "the real station purchase charges once and queues the original story line")
	key(KEY_B)
	await walk_to(Vector2(Bank.APPROACH.x, Bank.STATION_APRON.y))
	await walk_to(Bank.APPROACH)
	var behind_cabinet := Vector3(-8.93, 1.64, 6.3)
	var through_cabinet := Vector3(-5.24, 0.40, 5.49) - behind_cabinet
	t.check(game.ledger.bank.aim(behind_cabinet, through_cabinet, Main.VACUUM_REACH).id >= 0
		and game.bank_aim(behind_cabinet, through_cabinet) == null, "the cabinet occludes a valid bank ray")

	var cut_ticks := 0
	var cut_wall_ms := 0
	var pulses_before := pulses
	var top_seen := false
	var row_tick := ticks
	var row_start := Time.get_ticks_msec()
	for z in range(Bank.CUT.end.y - 1, Bank.CUT.position.y - 1, -2):
		var first := Vector2i(Bank.CUT.position.x, z)
		var front := game.ledger.bank.cell_corner(first).z + Bank.CELL_SIZE
		await walk_to(Vector2(Bank.APPROACH.x, front + 0.85))
		for attempt in 12:
			var left := game.ledger.bank.height(first)
			var right := game.ledger.bank.height(first + Vector2i(2, 0))
			if maxf(left, right) == 0.0:
				break
			var x := Bank.APPROACH.x + (-0.21 if left >= right else 0.21)
			look_at_target(Vector3(x, maxf(left, right) * 0.58, front - 0.003))
			await pulse()
			if not top_seen:
				top_seen = await check_lowered_top(first)
		t.check(game.ledger.bank.height(first) == 0.0 and game.ledger.bank.height(first + Vector2i(2, 0)) == 0.0,
			"directed vacuum opens both tiles through Z %.2f" % front)
		if z == Bank.CUT.end.y - 1:
			cut_ticks += ticks - row_tick
			cut_wall_ms += Time.get_ticks_msec() - row_start
			await reopen_partial()
			row_tick = ticks
			row_start = Time.get_ticks_msec()
	await walk_to(Vector2(Bank.APPROACH.x, 2.80))
	cut_ticks += ticks - row_tick
	cut_wall_ms += Time.get_ticks_msec() - row_start
	t.check(top_seen, "downward standing aim marks the top of a lowered tile without burying the ring")
	t.check(cut_ticks * DT <= 20.0, "directed cut and walk complete in %.2f s of 60 Hz gameplay (%.2f s headless wall time)" %
		[cut_ticks * DT, cut_wall_ms / 1000.0])
	await settle_view()
	check_view("Low")
	t.check(open_mesh_cut(), "settled bank body leaves the complete 1 × 3 m strip open")
	var expected_mask := old_mask.duplicate()
	var exact := trace.size() == 48
	for id in trace:
		exact = exact and expected_mask[id] == 1 and game.ledger.bank.owns(id)
		expected_mask[id] = 0
	var field: Field = game.ledger.fields[1]
	t.check(exact and field.points.size() == Field.DANCE and field.alive == expected_mask
		and field.points == original_positions and field.left == expected_mask.count(1) and field.live_pile == Field.PILE
		and game.ledger.bag == 49 and game.ledger.pending == 98,
		"48 unique bank IDs and the original held ID conserve all 1,380 IDs and all 240 live fan IDs")

	await walk_to(Vector2(Bank.APPROACH.x, Bank.STATION_APRON.y))
	await walk_to(Bank.STATION_APRON)
	var cash_before := game.ledger.cash
	key(KEY_E)
	key(KEY_E)
	await tick(0, ceili(game.ledger.unload_duration / DT) + 3)
	key(KEY_E)
	await tick(0, 2)
	t.check(game.near_station() and game.ledger.bag == 0 and game.ledger.pending == 0
		and game.ledger.cash == cash_before + 98 and game.ledger.fields[1].alive == expected_mask,
		"return through the cut and repeated E pay $98 exactly once")
	await stop_scene()
	await start_scene()
	t.check(game.ledger.cash == cash_before + 98 and game.ledger.bag == 0 and game.ledger.pending == 0
		and game.ledger.fields[1].alive == expected_mask and game.near_station(), "a second scene resume retains the settled payout and spent mask")
	await walk_to(Vector2(Bank.STATION_APRON.x, Bank.ENTRY.y))
	await walk_to(Bank.ENTRY)
	key(KEY_E)
	t.check(game.ledger.room == 0 and game.bank_view == null, "the return gate leads into the lobby")
	key(KEY_E)
	await settle_view()
	t.check(game.ledger.room == 1 and at() == Bank.ENTRY and game.bank_view != null
		and game.ledger.fields[1].alive == expected_mask, "normal dance-floor entry remounts the cleared bank with the same IDs")
	print("CUT %d IDs including 1 hand pickup; %d vacuum pulses; %.2f s active vacuum route, %.2f s headless wall time" %
		[trace.size(), pulses - pulses_before, cut_ticks * DT, cut_wall_ms / 1000.0])
	await stop_scene()
	await Main.Sounds.drain(self)
	t.finish(self)

func stage_legacy(path: String) -> PackedByteArray:
	var staged := Ledger.new()
	staged.setup(4819, path)
	staged.room = 1
	staged.cash = CASH
	staged.bag = 1
	staged.pending = 2
	staged.position = Vector3(-3.25, 0.0, 4.90)
	staged.fields[0].remove(PackedInt32Array(range(staged.gate_target())), staged.gate_target())
	var field: Field = staged.fields[1]
	var spent := staged.bank.id_at(Vector2i.ZERO, 0)
	field.remove(PackedInt32Array([spent, 0]), 2)
	var snapshot := staged.snapshot()
	snapshot.erase("bank_recipe")
	snapshot.revision = 1
	var payload := JSON.stringify(snapshot)
	var file := FileAccess.open(path.path_join("shift-1.save"), FileAccess.WRITE)
	file.store_line(payload.sha256_text())
	file.store_string(payload)
	file.close()
	return field.alive.duplicate()

func start_scene() -> void:
	game = Scene.instantiate()
	game.legacy_bank_fixture = true
	root.add_child(game)
	# Step the controller on real physics frames with the campaign's fixed 60 Hz delta.
	game.set_physics_process(false)
	if game.ledger.bank != null:
		game.ledger.bank.pieces_taken.connect(record)
	game._menu_action("start")
	await settle_view()

func stop_scene() -> void:
	game.cleaner_voice.clear()
	game.sound.stop_all()
	for player: AudioStreamPlayer in game.room_music._players:
		player.stop()
	game.queue_free()
	await create_timer(0.15).timeout

func reopen_partial() -> void:
	var mask: PackedByteArray = game.ledger.fields[1].alive.duplicate()
	var heights: PackedByteArray = game.ledger.bank._live_depths.duplicate()
	var bag := game.ledger.bag
	var pending := game.ledger.pending
	var previous_view := game.bank_view
	game._menu_action("low_graphics", true)
	await settle_view()
	t.check(not is_instance_valid(previous_view), "Low rebuild removes the old bank view")
	check_view("Low")
	game._menu_action("low_graphics", false)
	await settle_view()
	check_view("Normal")
	game._menu_action("low_graphics", true)
	game.checkpoint()
	await stop_scene()
	await start_scene()
	t.check(game.ledger.fields[1].alive == mask and game.ledger.bank._live_depths == heights
		and game.ledger.bag == bag and game.ledger.pending == pending and game.bank_view_low,
		"partial scene reload reconstructs the same cut, inventory and Low preset")

func check_view(preset: String) -> void:
	var bank := game.ledger.bank
	var field: Field = game.ledger.fields[1]
	var bank_views := 0
	for child in game.paper.get_children():
		bank_views += int(child is View)
	var hidden_owned := 0
	var old_pick_valid := true
	var excluded := game.ledger.loose_exclusion()
	for id in field.points.size():
		if bank.owns(id):
			hidden_owned += int(game.paper.chunk_for[id] == -1)
			old_pick_valid = old_pick_valid and id not in field.exposed(field.points[id], 0.1, 12, false, true, excluded)
	var seen := {}
	var folds_ok := true
	for id in game.bank_view.sample_ids():
		folds_ok = folds_ok and bank.is_live(id) and not seen.has(id)
		seen[id] = true
	t.check(bank_views == 1 and hidden_owned == Bank.ID_COUNT and old_pick_valid and folds_ok and not seen.is_empty()
		and game.bank_view.remesh_pending() == 0 and game.bank_view_low == (preset == "Low"),
		"%s uses one settled bank view and excludes all owning IDs from loose drawing and pickup" % preset)

func open_mesh_cut() -> bool:
	var corner := game.ledger.bank.cell_corner(Bank.CUT.position)
	var inside := Rect2(Vector2(corner.x, corner.z), Vector2(Bank.CUT.size) * Bank.CELL_SIZE).grow(-0.001)
	for child in game.bank_view.get_children():
		if child is MeshInstance3D and child.mesh != null:
			var vertices: PackedVector3Array = child.mesh.get_faces()
			for index in range(0, vertices.size(), 3):
				var middle := (vertices[index] + vertices[index + 1] + vertices[index + 2]) / 3.0
				if inside.has_point(game.flat(middle)):
					return false
	return true

func check_lowered_top(first: Vector2i) -> bool:
	for dx in [1, 2]:
		var cell := first + Vector2i(dx, 0)
		var height := game.ledger.bank.height(cell)
		if height <= 0.0 or height >= 1.58:
			continue
		look_at_target(game.ledger.bank.cell_corner(cell) + Vector3(0.125, height, 0.125))
		await tick()
		var hit := center_hit()
		if hit != null and hit.cell == cell and hit.normal == Vector3i.UP and marker_clear(hit):
			return true
	return false

func marker_clear(hit: Bank.Hit) -> bool:
	var normal := Vector3(hit.normal)
	var marker := game.aim_indicator
	if not marker.visible or not marker.global_basis.y.normalized().is_equal_approx(normal) \
			or not is_equal_approx((marker.global_position - hit.position).dot(normal), 0.028):
		return false
	var radius: float = marker.mesh.outer_radius
	for index in 8:
		var angle := index * TAU / 8.0
		var edge := marker.to_global(Vector3(cos(angle), 0.0, sin(angle)) * radius)
		var grid := edge - game.ledger.bank.origin
		var cell := Vector2i((Vector2(grid.x, grid.z) / Bank.CELL_SIZE).floor())
		if grid.y < game.ledger.bank.height(cell):
			return false
	return true

func center_hit() -> Bank.Hit:
	return game.bank_aim(game.camera.global_position, -game.camera.global_basis.z)

func record(ids: PackedInt32Array) -> void:
	trace.append_array(ids)
	pulses += 1

func pulse() -> void:
	var taken := trace.size()
	mouse(true)
	for frame in ceili(game.ledger.cadence() / DT) + 2:
		await tick()
		if trace.size() != taken:
			break
	mouse(false)

func at() -> Vector2:
	return game.flat(game.ledger.position)

func walk_to(target: Vector2) -> void:
	look_at_target(game.camera.global_position + Vector3.FORWARD)
	var dx := target.x - at().x
	await tick(KEY_D if dx > 0.0 else KEY_A, roundi(absf(dx) / (3.15 * DT)))
	var dz := target.y - at().y
	await tick(KEY_S if dz > 0.0 else KEY_W, roundi(absf(dz) / (3.15 * DT)))
	t.check(at().distance_to(target) <= 0.045, "walking input reaches %s" % target)

func look_at_target(target: Vector3) -> void:
	var direction := target - game.camera.global_position
	var yaw := atan2(-direction.x, -direction.z)
	var pitch := atan2(direction.y, game.flat(direction).length())
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(angle_difference(yaw, game.ledger.yaw), game.ledger.pitch - pitch) / Main.MOUSE_SCALE
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tick(code: Key = 0, count := 1) -> void:
	if code != 0:
		key_event(code, true)
	for frame in count:
		await physics_frame
		ticks += 1
		game._physics_process(DT)
	if code != 0:
		key_event(code, false)

func settle_view() -> void:
	for frame in 3:
		await process_frame

func mouse(held: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = held
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func key(code: Key) -> void:
	key_event(code, true)
	key_event(code, false)

func key_event(code: Key, held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = held
	Input.parse_input_event(event)
	Input.flush_buffered_events()
