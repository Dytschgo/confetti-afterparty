extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Scene = preload("res://main.tscn")
const Main = preload("res://game/main.gd")
const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")
const Pile = preload("res://game/buried/packed_pile.gd")
const View = preload("res://game/buried/packed_pile_view.gd")
const DT := 1.0 / 60.0
const CUT := Rect2i(60, 54, 4, 12) # X 2.5..3.5, Z 2.5..5.5, beside the runway.
const APRON := Vector2(-7.05, 6.4)

var t := Fixture.new("packed-campaign")
var game: Main
var path := ""

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	path = Fixture.arg("save-dir")
	if not t.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy" \
			and Fixture.flag("packed-trial") and not path.is_empty(), "trial uses a separate save, headless display and Dummy audio"):
		t.finish(self)
		return
	if not t.check(not FileAccess.file_exists(path.path_join("shift-1.save")), "source fixture begins empty"):
		t.finish(self)
		return
	check_save_boundaries()
	var staged := Ledger.new()
	staged.setup(4819, path)
	staged.cash = Ledger.FIRST_TOOL_COST
	staged.position = Vector3(-4.0, 0.0, 6.0)
	var lobby: Field = staged.fields[0]
	var before_gate := staged.gate_target() - 1
	lobby.remove(PackedInt32Array(range(before_gate)), before_gate)
	t.check(staged.save_game(), "pre-gate legacy save stages for isolated import")
	var original := FileAccess.get_file_as_bytes(path.path_join("shift-1.save"))
	if not await open_scene():
		t.finish(self)
		return
	t.check(game.ledger.cadence() == 0.84 and not game.ledger.gate_open() and game.packed_view == null,
		"the lobby keeps the original hand cadence, gate threshold and paper")
	game._menu_action("shop")
	game._menu_action("buy", "vacuum")
	t.check(game.ledger.cash == 0 and game.ledger.level("vacuum") == 1 and game.ledger.cadence() == 0.19,
		"the normal station purchase uses the original price and Lobby Vac cadence")
	game.set_mode("play")
	var entry_target: Vector2 = game.ledger.fields[0].points[before_gate]
	game.collect(entry_target)
	t.check(game.ledger.gate_open(), "original lobby cleanup opens the travel gate")
	if game.ledger.bag_units() > 0:
		unload()
	walk_to(Vector2(0.0, -7.8))
	game.interact()
	if not t.check(game.ledger.room == 1 and game.packed_view != null and game.bank_view == null and game.ledger.bank == null,
			"original gate loads the real dance venue with the packed renderer alone"):
		await close_scene()
		t.finish(self)
		return
	var field: Field = game.ledger.fields[1]
	var original_positions := field.points.duplicate()
	var original_mask := field.alive.duplicate()
	t.check(field.left == Field.DANCE and field.live_pile == Field.PILE and game.packed_view.instanced_count() == Ledger.PACKED_COUNT \
		and game.packed_view.layout == View.Layout.ALL_LIVE, "all 50,000 packed IDs draw alongside the original 1,380 IDs and 240 fan IDs")
	t.check(FileAccess.get_file_as_bytes(path.path_join("shift-1.save")) == original, "the trial has not rewritten the imported legacy snapshot")

	walk_to(Vector2(3.0, 6.4))
	var center := find_cut_hit()
	if not t.check(center != null, "first cut targets an exposed packed ID from the real camera"):
		await close_scene()
		t.finish(self)
		return
	game.packed_view.keep_uploads = true
	var art := game.packed_view.flight_art(center)
	var before := game.ledger.packed.depth(center.cell)
	game.collect(Vector2.INF, null, center)
	var first_pulse_seconds := ceilf(game.collect_wait / DT) * DT
	var sample: Dictionary = game.paper.flies[0]
	var socket: Transform3D = game.paper.global_transform.affine_inverse() * game.tool_animation.intake.global_transform
	var pose: Transform3D = game.paper.intake_pose(sample, socket)
	sample.time = sample.duration * 0.99
	var final_pose: Transform3D = game.paper.intake_pose(sample, socket)
	sample.time = 0.0
	game.paper.animate(0.0, game.tool_animation.intake)
	t.check(sample.id == center.id and sample.packed_art.art == art.art and pose.origin.is_equal_approx(art.origin) \
		and final_pose.origin.distance_to(socket.origin) < 0.22 and final_pose.basis.x.length() < pose.basis.x.length() \
		and game.paper.packed_effects.mesh == game.packed_view.flight_mesh(),
		"packed flight inherits the settled origin, original mesh and shape and contracts into the live intake")
	var chunk := game.packed_view.chunk_of_cell(center.cell)
	var uploaded := PackedInt32Array()
	for slot in game.packed_view.uploaded_count(chunk):
		uploaded.append(int(game.packed_view.uploaded_record(chunk, slot)[12]))
	var live_depth := game.ledger.packed.depth(center.cell)
	t.check(live_depth < before and not uploaded.has(center.id) and game.ledger.take_packed([center]).is_empty() \
		and (live_depth == 0 or uploaded.has(game.ledger.packed.id_at(center.cell, live_depth - 1))) \
		and game.packed_view.instanced_count() == game.ledger.packed.live_count and game.packed_view.pending() == 0,
		"the same pulse spends each ID once and uploads the freshly settled panel")
	check_shared_effect_cap(center.id, art)
	var prototype_bag := game.ledger.packed_bag
	var cash_before := game.ledger.cash
	var mask_before := game.ledger.packed.spent_mask()
	walk_to(Vector2(3.0, 6.4))
	walk_to(APRON)
	game.interact()
	game.ledger.step_unload(1.0, false)
	t.check(game.ledger.packed_bag == prototype_bag and game.ledger.cash == cash_before, "interrupted unload keeps packed mass and credit")
	unload()
	t.check(prototype_bag > 0 and prototype_bag < 100 and game.ledger.packed_carry == prototype_bag \
		and game.ledger.packed_bag == 0 and game.ledger.cash == cash_before and game.ledger.latest().packed_carry == prototype_bag,
		"sub-dollar unload checkpoints the exact carry without inventing a dollar or reporting cancellation")
	await close_scene()
	if not await open_scene():
		t.finish(self)
		return
	t.check(game.ledger.packed.spent_mask() == mask_before and game.ledger.packed_carry == prototype_bag \
		and game.packed_view.instanced_count() == Ledger.PACKED_COUNT - prototype_bag,
		"reopen restores the isolated payout carry, mask and renderer")
	t.check(not Ledger.new().setup(4819, path, 0, Ledger.PACKED_STRESS_COUNT) \
		and not Ledger.new().setup(4819, game.ledger.save_dir) \
		and Ledger.new().setup(4819, path), "stress and default launches cannot overwrite a 50k trial save")
	game._menu_action("low_graphics", true)
	t.check(game.packed_view.low and game.packed_view.instanced_count() == game.ledger.packed.live_count,
		"Low rebuild keeps all live IDs with the smaller mesh")
	walk_to(Vector2(3.0, 6.4))
	cut_strip(first_pulse_seconds)
	field = game.ledger.fields[1]
	t.check(field.alive == original_mask and field.points == original_positions and field.live_pile == Field.PILE,
		"the packed cut leaves every canonical ID, origin and fan ID intact")
	var total_taken := Ledger.PACKED_COUNT - game.ledger.packed.live_count
	walk_to(Vector2(3.0, 6.4))
	walk_to(APRON)
	unload()
	unload()
	@warning_ignore("integer_division")
	t.check(game.ledger.cash == cash_before + total_taken / 100 and game.ledger.packed_carry == total_taken % 100 \
		and game.ledger.bag_units() == 0, "repeated E pays the cut and previous fractional carry exactly once")
	check_fan(field)
	await close_scene()
	if await open_scene():
		t.check(game.ledger.fan and game.ledger.ending and game.ledger.lane_left() == 0 and not game.ledger.cleared[1] \
			and game.ledger.packed.live_count == Ledger.PACKED_COUNT - total_taken \
			and game.ledger.packed_carry == total_taken % 100,
			"completed fan lane reopens with the same packed remainder and no full-clear photo")
		await close_scene()
	check_full_clear()
	await Main.Sounds.drain(self)
	t.finish(self)

func check_save_boundaries() -> void:
	var protected_path := path.path_join("protected")
	var default := Ledger.new()
	default.setup(4819, protected_path)
	default.fields[0].remove(PackedInt32Array(range(default.gate_target())), default.gate_target())
	default.save_game()
	var original := FileAccess.get_file_as_bytes(protected_path.path_join("shift-1.save"))
	t.check(not Ledger.new().setup(4819, protected_path, 0, Ledger.PACKED_COUNT),
		"a legacy return to the lobby with an open gate cannot prove no dance visit")
	default.room = 1
	default.fields[1].remove(PackedInt32Array([0]), 1)
	default.save_game()
	t.check(not Ledger.new().setup(4819, protected_path, 0, Ledger.PACKED_COUNT) \
		and FileAccess.get_file_as_bytes(protected_path.path_join("shift-1.save")) == original \
		and not DirAccess.dir_exists_absolute(protected_path.path_join(Ledger.PACKED_TRIAL_DIR)),
		"an entered and touched default dance shift is refused and neither source slot is rewritten")
	var uncertain_path := path.path_join("uncertain")
	var uncertain := Ledger.new()
	uncertain.setup(4819, uncertain_path)
	uncertain.save_game()
	var torn := FileAccess.open(uncertain_path.path_join("shift-0.save"), FileAccess.WRITE)
	torn.store_string("torn newer slot")
	torn.close()
	t.check(not Ledger.new().setup(4819, uncertain_path, 0, Ledger.PACKED_COUNT),
		"an unreadable legacy slot cannot hide newer dance progress behind a usable older save")
	var stress := Ledger.new()
	if not t.check(stress.setup(212, "", 0, Ledger.PACKED_STRESS_COUNT) and stress.packed.initial_count == 100000 \
			and stress.packed.spent_mask().size() == 12500, "100k remains an exact-count stress recipe with its own bitset"):
		return
	stress.room = 1
	stress.bag = stress.capacity() - 1
	stress.packed_bag = Ledger.PACKED_PER_SLOT - 1
	var hit := stress.packed.aim(Vector3(3.0, 1.64, 6.4), Vector3(0, -0.4, -1), 3.8)
	t.check(hit.id >= 0 and stress.take_packed([hit, hit]).size() == 1 and stress.bag_full() \
		and stress.take(Vector2.ZERO).is_empty() and stress.take_packed([hit]).is_empty(),
		"one remaining centi-slot accepts one distinct packed piece and capacity blocks both ID spaces")

func open_scene() -> bool:
	game = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	if not t.check(game.packed_view != null or (game.ledger.room == 0 and game.ledger.packed != null), "main scene opts into the isolated trial"):
		return false
	game._menu_action("start")
	await process_frame
	return true

func close_scene() -> void:
	game.cleaner_voice.clear()
	game.sound.stop_all()
	for player: AudioStreamPlayer in game.room_music._players:
		player.stop()
	game.queue_free()
	await create_timer(0.20).timeout

func walk_to(target: Vector2) -> float:
	var ticks := 0
	while game.flat(game.ledger.position).distance_to(target) > 0.001 and ticks < 300:
		var from := game.flat(game.ledger.position)
		game.move_player((target - from).limit_length(3.15 * DT))
		if game.flat(game.ledger.position).is_equal_approx(from):
			break
		ticks += 1
	game.update_pose()
	return ticks * DT

func look_at(target: Vector3) -> void:
	var ray := game.camera.global_position.direction_to(target)
	game.ledger.yaw = atan2(-ray.x, -ray.z)
	game.ledger.pitch = asin(ray.y)
	game.update_pose()

func unload() -> void:
	game.interact()
	game.interact()
	game._physics_process(game.ledger.unload_duration + DT)

func check_shared_effect_cap(id: int, art: Dictionary) -> void:
	game.paper.picked_packed(PackedInt32Array(range(id, id + 1)), {id: art})
	for index in game.paper.EFFECT_LIMIT:
		game.paper.picked_packed(PackedInt32Array([id]), {id: art})
	game.paper.animate(0.0, game.tool_animation.intake)
	t.check(game.paper.flies.size() == game.paper.EFFECT_LIMIT and game.paper.effects.visible_instance_count \
		+ game.paper.packed_effects.visible_instance_count == game.paper.EFFECT_LIMIT, "packed intake respects the existing shared effect limit")
	game.paper.cancel_intake()

func find_cut_hit() -> Pile.Hit:
	var pile := game.ledger.packed
	for z in range(CUT.end.y - 1, CUT.position.y - 1, -1):
		var best := -1
		for x in range(CUT.position.x, CUT.end.x):
			var cell := pile.cell_index(Vector2i(x, z))
			if pile.depth(cell) > pile.depth(best):
				best = cell
		if best < 0:
			continue
		var corner := pile.cell_corner(best)
		look_at(corner + Vector3(0.125, pile.height(best) * 0.58, Pile.CELL_SIZE - 0.012))
		var hit := game.packed_focus(game.floor_aim())
		if hit != null:
			return hit
	return null

func cut_strip(first_pulse_seconds: float) -> void:
	var modeled := first_pulse_seconds
	var pulses := 1
	var pile := game.ledger.packed
	for z in range(CUT.end.y - 1, CUT.position.y - 1, -1):
		var face_z := pile.cell_corner(pile.cell_index(Vector2i(CUT.position.x, z))).z + Pile.CELL_SIZE
		modeled += walk_to(Vector2(3.0, face_z + 0.85))
		for attempt in 28:
			var remains := false
			for x in range(CUT.position.x, CUT.end.x):
				remains = remains or pile.depth_at(Vector2i(x, z)) > 0
			if not remains:
				break
			var center := find_cut_hit()
			if center == null:
				break
			var before := pile.live_count
			game.collect(Vector2.INF, null, center)
			if pile.live_count == before:
				break
			modeled += ceilf(game.collect_wait / DT) * DT
			pulses += 1
			game.paper.animate(game.collect_wait, game.tool_animation.intake)
	var remaining := 0
	for z in range(CUT.position.y, CUT.end.y):
		for x in range(CUT.position.x, CUT.end.x):
			remaining += pile.depth_at(Vector2i(x, z))
	modeled += walk_to(Vector2(3.0, 3.0))
	t.check(remaining == 0 and game.flat(game.ledger.position).is_equal_approx(Vector2(3.0, 3.0)) and modeled <= 20.0,
		"1 × 3 m cut uses %d pulses and %.2f s of modeled 60 Hz sweep and walk, %d IDs remain in the cut" % [pulses, modeled, remaining])

func check_fan(field: Field) -> void:
	walk_to(Vector2(0.0, 6.4))
	walk_to(Vector2(0.0, -2.5))
	walk_to(Vector2(-5.7, -2.5))
	for pulse in 45:
		if game.ledger.relic:
			break
		if game.ledger.bag_full():
			walk_to(Vector2(0.0, -2.5))
			station_from_lane()
			walk_to(Vector2(0.0, -2.5))
			walk_to(Vector2(-5.7, -2.5))
		var highest := -1
		for id: int in field.bank_papers:
			if id < field.pile_begin and field.alive[id] and (highest < 0 or field.heights[id] > field.heights[highest]):
				highest = id
		collect_loose(field, highest)
	inspect_find(&"skate")
	t.check(game.ledger.relic and game.venue.relic_display.visible,
		"the reserved skate path reaches and reveals the original relic (at %s, %d cover IDs left)" %
		[game.flat(game.ledger.position), field.remaining(field.relic_begin, field.pile_begin)])
	walk_to(Vector2(0.0, -2.5))
	station_from_lane()
	walk_to(Vector2(0.0, -5.75))
	walk_to(Vector2(6.35, -5.75))
	for pulse in 16:
		if game.ledger.remote:
			break
		collect_loose(field, first_live(field, range(field.remote_begin, field.relic_begin)))
	inspect_find(&"remote")
	game.interact()
	t.check(game.ledger.remote and not game.venue.remote_display.visible and game.fan_time == 0.0 \
		and field.lane_obstructions() > 0, "the original remote is accessible and the fan still waits for its original runway paper")
	walk_to(Vector2(0.0, -5.75))
	clear_lane(field, field.lane_ids)
	walk_to(Vector2(0.0, -5.75))
	walk_to(Vector2(6.35, -5.75))
	game.interact()
	t.check(is_equal_approx(game.fan_time, Main.FAN_BLAST_DURATION), "the original E interaction starts the short stage-fan sequence")
	game._physics_process(Main.FAN_BLAST_DURATION + DT)
	var fan_ids := PackedInt32Array(range(field.pile_begin, field.points.size()))
	var landed := true
	for id in fan_ids:
		landed = landed and field.points[id] == field.lane_destination(id) and game.ledger.packed.height_at(field.points[id]) == 0.0
	t.check(game.ledger.fan and landed and game.ledger.lane_left() == Field.PILE,
		"all original fan IDs land on the reserved lane while most packed paper remains")
	walk_to(Vector2(0.0, -5.75))
	clear_lane(field, fan_ids)
	t.check(game.ledger.ending and game.ledger.lane_left() == 0 and not game.ledger.cleared[1],
		"ordinary lane pickup completes the shift independently of the packed pile")

func station_from_lane() -> void:
	walk_to(Vector2(0.0, 6.4))
	walk_to(APRON)
	unload()
	walk_to(Vector2(0.0, 6.4))

func clear_lane(field: Field, ids: Array) -> void:
	for pulse in 130:
		var id := first_live(field, ids)
		if id < 0:
			return
		if game.ledger.bag_full():
			station_from_lane()
		walk_to(Vector2(0.0, field.points[id].y + 0.9))
		collect_loose(field, id)

func first_live(field: Field, ids: Array) -> int:
	for id: int in ids:
		if field.alive[id]:
			return id
	return -1

# This route advances the scene manually. Inspect each earned item before
# trying to move on, exactly as the player has to do.
func inspect_find(item: StringName) -> void:
	if not t.check(game.finds.pending == [item], "one pending discovery for " + str(item)):
		return
	game._process(DT)
	if t.check(game.finds.current != null, "turntable opens for " + str(item)):
		game.finds.current.dismiss()

func collect_loose(field: Field, id: int) -> void:
	if id < 0:
		return
	var point := field.points[id]
	look_at(Vector3(point.x, field.heights[id], point.y))
	var aimed := game.floor_aim()
	if aimed.is_finite() and game.packed_focus(aimed) == null:
		game.collect(aimed)
		game.paper.animate(game.collect_wait, game.tool_animation.intake)

func check_full_clear() -> void:
	var ledger := Ledger.new()
	if not t.check(ledger.setup(4819, "", 0, Ledger.PACKED_COUNT), "independent last-piece fixture builds"):
		return
	ledger.room = 1
	var pile := ledger.packed
	var field: Field = ledger.fields[1]
	field.remove(PackedInt32Array(range(Field.DANCE)), Field.DANCE)
	var mask := pile.spent_mask()
	mask.fill(255)
	mask[0] = 254
	pile.restore(mask)
	t.check(ledger.reward_clear() == 0 and not ledger.cleared[1], "an empty original field still waits on the last packed piece")
	var hit := Pile.Hit.new()
	hit.id = 0
	hit.cell = pile.cell_of(0)
	hit.layer = 0
	hit.normal = Vector3i.UP
	var taken := ledger.take_packed([hit])
	t.check(taken == PackedInt32Array([0]) and ledger.reward_clear() == 350 and ledger.cleared[1] \
		and ledger.reward_clear() == 0, "the final packed ID unlocks full clear and the original bonus exactly once")
