extends SceneTree
## Opt-in fixed-tick fan and collapse proof. Stage prerequisites in a fresh isolated save.
## packed_chokepoint_native.gd extends this proof for the opt-in native benchmark. The hooks
## below (proof_display, fan_frame, finish) are no-ops here, so the headless proof is unchanged.

const Scene = preload("res://main.tscn")
const Main = preload("res://game/main.gd")
const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")
const Pile = preload("res://game/buried/packed_pile.gd")
const View = preload("res://game/buried/packed_pile_view.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const Trace = preload("res://verify/buried_trace.gd")
const DT := 1.0 / 60.0
const SEED := 4819

var t := Fixture.new("packed-chokepoint")
var trace := Trace.new()
var path := ""
var game: Main
var replays := []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	path = Fixture.arg("save-dir")
	if not t.check(proof_display() and AudioServer.get_driver_name() == "Dummy"
			and Fixture.flag("packed-chokepoint-proof") and not path.is_empty()
			and not DirAccess.dir_exists_absolute(path.path_join(Ledger.CHOKEPOINT_DIR)),
			"headless Dummy, explicit opt-in and fresh experiment save") \
			or not t.check(trace.read_sources("res://verify"), "pinned fixture: " + trace.error):
		finish()
		return
	var staged := Ledger.new()
	if not t.check(staged.setup(SEED, path, 0, Ledger.PACKED_STRESS_COUNT, true), "create isolated 100k shift"):
		finish()
		return
	staged.room = 1
	staged.remote = true
	staged.relic = true
	staged.levels = {"vacuum": 1, "capacity": 3}
	var switch := point("fan_switch")
	staged.position = Vector3(switch.x, 0.0, switch.y)
	var field: Field = staged.fields[1]
	var runway := field.lane_ids.duplicate()
	var staged_taken := staged._commit_pickup(runway)
	var staged_payout := runway.size() * 2
	if not t.check(staged_taken == runway and staged.begin_unload()
			and staged.step_unload(3.0, true) == staged_payout and staged.save_game(),
			"stage remote, cleared loose runway and exact $" + str(staged_payout) + " runway payout"):
		finish()
		return
	var before := model_slots(staged.packed)
	var initial_hash := state_hash(staged, before)
	var original_loose := field.alive.duplicate()
	var expected_moved := barrier_tops(staged.packed)
	var terrain_before := scored(staged.packed)
	t.check(point("lane_far").distance_to(point("lane_near")) >= 10.0
		and trace.manifest.geometry.clear_corridor_width_m == 2.0, "authored lane includes a 10 m span with 2 m clearance")

	open_scene()
	t.check(state_hash(game.ledger, model_slots(game.ledger.packed)) == initial_hash
		and game.packed_view.instanced_count() == 100000 and service_open(), "pre-switch disk reload and clear service approach")
	t.check(blocked_walk(), "the player can approach the barrier but cannot cross it before the fan")
	await close_scene()
	open_scene()
	press_e()
	t.check(game.fan_time == Main.FAN_BLAST_DURATION and game.paper.flies.size() > 0,
		"the real E interaction confirms the switch and starts the original gust")
	for tick in 60:
		game._physics_process(DT)
		game.paper.animate(DT, game.tool_animation.intake)
	t.check(game.fan_time > 0.0 and not game.ledger.fan and not lane_open()
		and game.paper.flies.size() > 0, "one active second into the gust the route is still blocked")
	game.checkpoint()
	var torn_slot := game.ledger.save_dir.path_join("shift-%d.save.writing" % ((game.ledger.revision + 1) % 2))
	var torn := FileAccess.open(torn_slot, FileAccess.WRITE)
	if t.check(torn != null, "stage an interrupted write to the next save slot"):
		torn.store_string("incomplete snapshot")
		torn.close()
	await close_scene()
	open_scene()
	t.check(game.fan_time == 0.0 and game.paper.flies.is_empty() and not lane_open()
		and state_hash(game.ledger, model_slots(game.ledger.packed)) == initial_hash,
		"interrupted gust reopens at the exact pre-fan state")

	var results := []
	for replay in 2:
		var low := replay == 1
		if low:
			game.rebuild_packed_view(true)
		var view := game.packed_view
		view.keep_uploads = true
		# Capture pre-fan submissions as well, so the audit includes chunks settlement never touches.
		for chunk in view.chunk_count():
			view._mark(chunk)
		view.flush()
		var rebuilds: int = view.stats.rebuilds
		var allocations: int = view.stats.allocations
		var ticks: int = await run_fan()
		t.check(game.packed_view == view and view.stats.rebuilds - rebuilds == 4
			and view.stats.allocations == allocations and view.low == low
			and view.mesh_triangles() == (View.LOW_RIM if low else View.NORMAL_RIM)
			and view.flight_mesh().surface_get_material(0).get_shader_parameter("use_atlas") == not low
			and game.paper.packed_effects.mesh == view.flight_mesh(),
			"settlement refreshes four chunks in place and preserves the selected paper preset")
		var after := model_slots(game.ledger.packed)
		var moved := audit_movement(before, after, expected_moved)
		var terrain_after := scored(game.ledger.packed)
		t.check(ticks > 0 and ticks * DT <= 20.0 and service_open()
			and terrain_after == terrain_before and terrain_after.above_eye >= 2215
			and terrain_after.crest_m >= 2.0 and terrain_after.crest_m <= 2.6,
			"fixed route opens within the active simulation budget and preserves coverage and crest")
		t.check(moved.exact and moved.count <= 512 and moved.max_m <= 1.0,
			"only the authored top IDs move, each to its supported destination within 1 m")
		t.check(game.paper.flies.is_empty() and game.paper.effects.visible_instance_count == 0
			and game.paper.packed_effects.visible_instance_count == 0
			and all_live_valid(after, expected_moved) and loose_landed(original_loose),
			"all IDs conserved, supported and drawn, with original fan landings and no flights after settle")
		var settled_hash := state_hash(game.ledger, after)
		await close_scene()
		open_scene()
		t.check(lane_open() and service_open() and game.ledger.fan
			and state_hash(game.ledger, model_slots(game.ledger.packed)) == settled_hash,
			"post-fan disk reload preserves both ID layouts and the open route")
		var payout := return_and_unload(expected_moved, staged_payout)
		var paid_hash := state_hash(game.ledger, model_slots(game.ledger.packed))
		await close_scene()
		open_scene()
		t.check(game.ledger.cash == staged_payout + 1 and game.ledger.packed_carry == 1
			and state_hash(game.ledger, model_slots(game.ledger.packed)) == paid_hash,
			"post-unload reload keeps the exact spent IDs and fractional credit")
		results.append({"ticks": ticks, "active_seconds": ticks * DT, "movement": moved,
			"settled_sha256": settled_hash, "paid_sha256": paid_hash, "payout": payout})
		await close_scene()
		if replay == 0:
			# Recommit the pre-switch state through the normal alternating save slots.
			var latest := Ledger.new()
			if not t.check(latest.setup(SEED, path, 0, Ledger.PACKED_STRESS_COUNT, true), "read revision for replay"):
				break
			staged.revision = latest.revision
			t.check(staged.save_game(), "restore the same staged checkpoint for a second run")
			open_scene()
	replays = results
	t.check(results.size() == 2 and results[0] == results[1], "replay has equal timing, ID layout, payouts and state hashes")
	old_stress_reload()
	print(JSON.stringify({"seed": SEED, "terrain": terrain_before, "initial_sha256": initial_hash,
		"scored_mask_sha256": Trace.sha256(trace.sources[Trace.MASK]), "replays": results}))
	await Fixture.drain_audio(self, 0.2)
	finish()

func proof_display() -> bool:
	return DisplayServer.get_name() == "headless" and not Fixture.flag("packed-chokepoint-native")

## Called before the first fan tick (0) and after every tick. The headless proof draws no frames.
func fan_frame(_tick: int, _open: bool) -> void:
	pass

func finish() -> void:
	t.finish(self)

func open_scene() -> void:
	game = Scene.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.set_mode("play")

func close_scene() -> void:
	game.cleaner_voice.clear()
	game.sound.stop_all()
	for player: AudioStreamPlayer in game.room_music._players:
		player.stop()
	game.queue_free()
	await create_timer(0.2).timeout

func old_stress_reload() -> void:
	var old := Ledger.new()
	if not t.check(old.setup(SEED, path, 0, Ledger.PACKED_STRESS_COUNT)
			and old.packed.recipe_version == Pile.CAMPAIGN_RECIPE_VERSION,
			"old 100k trial still selects recipe 2 in its own sibling directory"):
		return
	old.room = 1
	old.remote = true
	var hit := old.packed.aim(Vector3(3.0, 1.64, 6.4), Vector3(0, -0.35, -1), 2.75)
	var taken := old.take_packed([hit])
	var saved := taken.size() == 1 and old.fan_on() and old.save_game()
	var reopened := Ledger.new()
	t.check(saved and reopened.setup(SEED, path, 0, Ledger.PACKED_STRESS_COUNT)
		and reopened.packed.recipe_version == Pile.CAMPAIGN_RECIPE_VERSION
		and reopened.packed_bag == 1 and reopened.fan
		and state_hash(reopened, model_slots(reopened.packed)) == state_hash(old, model_slots(old.packed)),
		"old 100k recipe reloads exact held ID and settled fan alongside the proof save")

func press_e() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.pressed = true
	game._input(event)

func run_fan() -> int:
	press_e()
	if not t.check(game.fan_time == Main.FAN_BLAST_DURATION and not lane_open(), "confirmed switch starts with blocked route"):
		return -1
	game.set_mode("pause")
	game._physics_process(1.0)
	t.check(game.fan_time == Main.FAN_BLAST_DURATION and not lane_open(), "paused time does not advance the fan")
	game.set_mode("play")
	await fan_frame(0, false)
	for ticks in range(1, 1201):
		game._physics_process(DT)
		game.paper.animate(DT, game.tool_animation.intake)
		var open := lane_open()
		await fan_frame(ticks, open)
		if open:
			return ticks
	return -1

func point(name: String) -> Vector2:
	var coords: Array = trace.fixture.waypoints_xz_mm[name]
	return Vector2(coords[0], coords[1]) / 1000.0

func route_open(route: Array) -> bool:
	var radius: float = trace.manifest.geometry.clear_corridor_width_m / 2.0
	for index in range(1, route.size()):
		if not game.ledger.packed.can_walk_axis(point(route[index - 1]), point(route[index]), radius):
			return false
	return true

func lane_open() -> bool:
	return route_open(trace.fixture.lane_route)

func service_open() -> bool:
	return route_open(trace.fixture.service_route)

func move_to(target: Vector2) -> bool:
	for tick in 300:
		var current := game.flat(game.ledger.position)
		if current.distance_to(target) < 0.001:
			game.update_pose()
			return true
		game.move_player((target - current).limit_length(3.15 * DT))
		if game.flat(game.ledger.position).is_equal_approx(current):
			break
	game.update_pose()
	return false

func blocked_walk() -> bool:
	if lane_open() or not move_to(point("lane_far")) or not move_to(point("lane_near") - Vector2(0.0, 0.5)):
		return false
	# Sample across the reserved 3 m runway at the obstruction, independent of the traced centerline.
	for x in range(-12, 13):
		if game.ledger.packed.can_stand_at(Vector2(x * 0.125, 2.875), Main.PLAYER_RADIUS):
			return false
	return not move_to(point("apron_turn"))

func barrier_tops(pile: Pile) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for z in range(54, 57):
		for x in range(44, 56):
			var cell := pile.cell_index(Vector2i(x, z))
			ids.append(pile.id_at(cell, 4))
	return ids

func model_slots(pile: Pile) -> PackedInt32Array:
	var slots := PackedInt32Array()
	slots.resize(pile.initial_count)
	slots.fill(-1)
	for cell in pile.cell_count():
		for layer in pile.depth(cell):
			var id := pile.id_at(cell, layer)
			if not pile.is_live(id) or slots[id] != -1 or pile.cell_of(id) != cell or pile.layer_of(id) != layer:
				t.check(false, "invalid or duplicate supported slot for " + str(id))
				continue
			slots[id] = cell * Pile.MAX_LAYERS + layer
	return slots

func audit_movement(before: PackedInt32Array, after: PackedInt32Array, expected: PackedInt32Array) -> Dictionary:
	var moved := PackedInt32Array()
	var max_m := 0.0
	var exact := true
	for id in before.size():
		if before[id] == after[id]:
			continue
		moved.append(id)
		@warning_ignore("integer_division")
		var gap_cells := after[id] / Pile.MAX_LAYERS - before[id] / Pile.MAX_LAYERS
		var delta_y := (after[id] % Pile.MAX_LAYERS - before[id] % Pile.MAX_LAYERS) * Pile.LAYER_HEIGHT
		exact = exact and gap_cells == 3 * Pile.GRID.x and after[id] % Pile.MAX_LAYERS == 0
		max_m = maxf(max_m, Vector2(3 * Pile.CELL_SIZE, delta_y).length())
	return {"count": moved.size(), "max_m": max_m, "exact": exact and moved == expected}

func scored(pile: Pile) -> Dictionary:
	var mask := trace.floor_mask
	var origin_mm := Vector2(Pile.ROOM_ORIGIN.x, Pile.ROOM_ORIGIN.z) * 1000.0
	t.check(mask.grid == Pile.GRID and mask.origin_mm == Vector2i(origin_mm) and mask.cell_mm == 250
		and mask.scoring_rect.get_area() == 4428, "fixed 25 × 22 m grid and scoring mask")
	var high := 0
	var accessible_high := 0
	var accessible := 0
	var crest := 0.0
	var walk := rect_mm(trace.fixture.geometry.walk_aabb_xz_mm)
	var station := rect_mm(trace.fixture.geometry.station_blocker_aabb_xz_mm)
	for cell in pile.cell_count():
		var height := pile.height(cell)
		crest = maxf(crest, height)
		var coord := pile.cell_coord(cell)
		var center := Vector2(mask.center_mm(coord)) / 1000.0
		high += int(mask.score_index(coord) >= 0 and height > 1.64)
		if walk.has_point(center) and not station.has_point(center):
			accessible += 1
			accessible_high += int(height > 1.64)
	return {"above_eye": high, "crest_m": crest, "accessible_above_eye": accessible_high, "accessible_cells": accessible}

func rect_mm(edges: Array) -> Rect2:
	var low := Vector2(edges[0], edges[1]) / 1000.0
	return Rect2(low, Vector2(edges[2], edges[3]) / 1000.0 - low)

func all_live_valid(slots: PackedInt32Array, moved: PackedInt32Array) -> bool:
	var pile: Pile = game.ledger.packed
	var original: View = game.packed_view
	if original.layout != View.Layout.ALL_LIVE or original.instanced_count() != 100000 or original.pending() != 0:
		return false
	var audit := View.new()
	audit.keep_uploads = true
	audit.setup(pile, game.get_world_3d().scenario, View.Layout.ALL_LIVE, original.low)
	var exact := match_fresh_view(original, audit, moved)
	audit.free()
	t.check(exact, "settlement matches every raw instance record and each moved ID's collection pose from a fresh view")
	var records := original.uploaded_records()
	if records.size() != slots.size() * View.STRIDE:
		return false
	var seen := PackedByteArray()
	seen.resize(slots.size())
	for start in range(0, records.size(), View.STRIDE):
		var id := int(records[start + 12])
		if id < 0 or id >= seen.size() or seen[id] or slots[id] < 0:
			return false
		seen[id] = 1
		@warning_ignore("integer_division")
		var corner := pile.cell_corner(slots[id] / Pile.MAX_LAYERS)
		var offset := Vector3(records[start + 3], records[start + 7], records[start + 11]) - corner
		if offset.x < 0.0 or offset.x >= Pile.CELL_SIZE or offset.z < 0.0 or offset.z >= Pile.CELL_SIZE \
				or floori(offset.y / Pile.LAYER_HEIGHT) != slots[id] % Pile.MAX_LAYERS:
			return false
	return seen.count(1) == slots.size()

func match_fresh_view(view: View, fresh: View, moved: PackedInt32Array) -> bool:
	for chunk in view.chunk_count():
		var count := fresh.uploaded_count(chunk)
		var end := count * View.STRIDE
		if view.uploaded_count(chunk) != count or view._uploads[chunk].slice(0, end).to_byte_array() \
				!= fresh._uploads[chunk].slice(0, end).to_byte_array():
			return false
	var pile: Pile = game.ledger.packed
	for id in moved:
		var center := pile.cell_corner(pile.cell_of(id)) + Vector3(0.125, 1.0, 0.125)
		var hit := pile.aim(center, Vector3.DOWN, 1.1)
		if hit.id != id or view.flight_art(hit) != fresh.flight_art(hit):
			return false
	return true

func loose_landed(original: PackedByteArray) -> bool:
	var field: Field = game.ledger.fields[1]
	if field.alive != original or not Fixture.index_valid(field) or field.live_pile != Field.PILE:
		return false
	for id in range(field.pile_begin, field.points.size()):
		if not field.alive[id] or field.points[id] != field.lane_destination(id) or field.heights[id] != 0.0 \
				or game.ledger.packed.height_at(field.points[id]) > 0.0:
			return false
	return true

func return_and_unload(moved: PackedInt32Array, baseline_cash: int) -> Dictionary:
	var traversed := true
	for waypoint: String in ["lane_far", "lane_near", "apron_turn", "station_use"]:
		traversed = move_to(point(waypoint)) and traversed
	t.check(traversed and game.near_station(), "real collision permits the complete walk from switch back to the station")
	var pile: Pile = game.ledger.packed
	var remaining: PackedInt32Array = moved.duplicate()
	for cell in pile.cell_count():
		if remaining.size() == 101:
			break
		if pile.depth(cell) > 10:
			remaining.append(pile.id_at(cell, pile.depth(cell) - 1))
	var spent := PackedInt32Array()
	for id in remaining:
		var cell := pile.cell_of(id)
		var origin := pile.cell_corner(cell) + Vector3(0.125, 3.0, 0.125)
		var hit := pile.aim(origin, Vector3.DOWN, 3.1)
		if hit.id != id:
			break
		spent.append_array(game.ledger.take_packed([hit, hit]))
	var mask := pile.spent_mask()
	t.check(spent == remaining and spent.size() == 101 and pile.live_count == 99899
		and game.ledger.packed_bag == 101 and game.ledger.pending_text() == "$1.01"
		and game.ledger.cash == baseline_cash, "exact 101 packed IDs held once, including all 36 relocated IDs")
	for id in pile.initial_count:
		if pile.is_live(id) == spent.has(id):
			t.check(false, "world and bag IDs disagree at " + str(id))
			break
	press_e()
	for tick in 170:
		game._physics_process(DT)
	press_e()
	t.check(game.ledger.cash == baseline_cash + 1 and game.ledger.packed_carry == 1
		and game.ledger.bag_units() == 0 and game.ledger.unload_elapsed < 0.0
		and pile.spent_mask() == mask and game.ledger.reward_clear() == 0, "station pays one dollar once with one cent carried and no clear bonus")
	return {"ids": Array(spent), "cash_delta": game.ledger.cash - baseline_cash, "carry_cents": game.ledger.packed_carry}

func state_hash(ledger: Ledger, slots: PackedInt32Array) -> String:
	var state := ledger.snapshot()
	state.erase("revision")
	var field: Field = ledger.fields[1]
	# A JSON round trip gives in-memory fixture integers the same representation as disk values.
	return JSON.stringify([JSON.parse_string(JSON.stringify(state)), Trace.sha256(slots.to_byte_array()),
		Trace.sha256(field.points.to_byte_array()), Trace.sha256(field.heights.to_byte_array())]).sha256_text()
