extends SceneTree
## Opt-in 100k coverage experiment. Uses no game save or main scene.

const Pile = preload("res://game/buried/packed_pile.gd")
const View = preload("res://game/buried/packed_pile_view.gd")
const Field = preload("res://game/paper_field.gd")
const Trace = preload("res://verify/buried_trace.gd")
const Route = preload("res://verify/focused/packed_pile_route.gd")
const Harness = preload("res://verify/focused/fixture.gd")

var checks := Harness.new("packed-coverage-v3")
var trace := Trace.new()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not checks.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
			"headless display and Dummy audio") \
			or not checks.check(trace.read_sources("res://verify"), "resolve pinned fixture: " + trace.error):
		checks.finish(self)
		return
	var mask := trace.floor_mask
	var origin_mm := Vector2(Pile.ROOM_ORIGIN.x, Pile.ROOM_ORIGIN.z) * 1000.0
	if not checks.check(mask.grid == Pile.GRID and mask.origin_mm == Vector2i(origin_mm)
			and mask.cell_mm == roundi(Pile.CELL_SIZE * 1000.0), "pile grid matches the pinned floor mask"):
		checks.finish(self)
		return
	checks.check(not Pile.new().setup(4819, 50000, Pile.COVERAGE_EXPERIMENT_VERSION), "recipe 3 only accepts 100k")
	var baseline := Pile.new()
	if not checks.check(baseline.setup(4819, Pile.COVERAGE_EXPERIMENT_COUNT), "recipe 1 baseline builds"):
		checks.finish(self)
		return
	var baseline_metrics := _coverage(baseline)
	checks.check(baseline_metrics.scoring_above_eye_cells == 1901, "recipe 1 reproduces the baseline")
	print(JSON.stringify({"version": baseline.recipe_version, "seed": 4819, "terrain": baseline_metrics}))
	var scenario := RenderingServer.scenario_create()
	var seeds: Array = trace.manifest.seeds.level_4_and_5.duplicate()
	for seed in trace.manifest.seeds.level_3:
		if not seeds.has(seed):
			seeds.append(seed)
	for seed in seeds:
		_prove(int(seed), scenario)
	RenderingServer.free_rid(scenario)
	checks.finish(self)

func _prove(seed: int, scenario: RID) -> void:
	var pile := Pile.new()
	var started := Time.get_ticks_usec()
	var built := pile.setup(seed, Pile.COVERAGE_EXPERIMENT_COUNT, Pile.COVERAGE_EXPERIMENT_VERSION)
	var build_usec := Time.get_ticks_usec() - started
	if not checks.check(built, "%d builds 100k with recipe 3" % seed):
		return
	var terrain := _coverage(pile)
	var minimum: int = int(trace.manifest.geometry.level_5_min_above_eye_cells)
	checks.check(terrain.scoring_above_eye_cells >= minimum and terrain.crest_m >= 2.0 and terrain.crest_m <= 2.6,
		"%d coverage and crest: %d/%d, %.2f m" % [seed, terrain.scoring_above_eye_cells, terrain.scoring_cells, terrain.crest_m])
	checks.check(terrain.outside_footprint_cells == 0, "%d all columns stay inside the reserved footprint" % seed)
	var blocked := _blocked_routes(pile)
	checks.check(blocked.is_empty(), "%d blocked service, lane or authored stances: %s" % [seed, blocked])
	var view := View.new()
	view.keep_uploads = true
	view.setup(pile, scenario, View.Layout.ALL_LIVE)
	var initial := _audit_ids(pile, view)
	checks.check(initial.first_bad_id == null and initial.live == Pile.COVERAGE_EXPERIMENT_COUNT,
		"%d all initial IDs have one supported slot and one instance: %s" % [seed, initial])
	var fan := _fan_landing(pile, seed)
	checks.check(fan.conflicts == 0 and fan.landed == Field.PILE and fan.ids_preserved,
		"%d original fan landing fixture conserves its IDs and remains clear of packed paper: %s" % [seed, fan])
	var hit := pile.aim(Vector3(3.0, Route.EYE, 6.4), Vector3(0.0, -0.35, -1.0), Route.REACH)
	var taken := pile.take_hits([hit, hit], 6)
	view.flush()
	var settled := _audit_ids(pile, view)
	var restored := Pile.new()
	var replay := restored.setup(seed, Pile.COVERAGE_EXPERIMENT_COUNT, Pile.COVERAGE_EXPERIMENT_VERSION) \
		and restored.initial_depths() == pile.initial_depths() and restored.restore(pile.spent_mask()) \
		and restored.live_depths() == pile.live_depths()
	# Only the used prefix of each column matters. The suffix can contain stale slots.
	for cell in pile.cell_count():
		for layer in pile.depth(cell):
			replay = replay and restored.id_at(cell, layer) == pile.id_at(cell, layer)
	checks.check(taken.size() == 1 and taken[0] == hit.id and settled.first_bad_id == null
		and settled.live + taken.size() == initial.live and replay,
		"%d one distinct pickup settles and replays the exact live slots: %s" % [seed, settled])
	print(JSON.stringify({"version": pile.recipe_version, "seed": seed, "terrain": terrain,
		"depths_sha256": Trace.sha256(pile.initial_depths()), "setup_usec": build_usec,
		"blocked": blocked, "initial_ids": initial, "fan": fan, "taken": Array(taken), "settled_ids": settled, "replay": replay}))
	view.free()

func _coverage(pile: Pile) -> Dictionary:
	var mask := trace.floor_mask
	var geometry: Dictionary = trace.fixture.geometry
	var walk := _rect_mm(geometry.walk_aabb_xz_mm)
	var station := _rect_mm(geometry.station_blocker_aabb_xz_mm)
	var eye := float(trace.manifest.geometry.camera_eye_m)
	var terrain := Route.terrain(pile)
	terrain.scoring_cells = mask.scoring_rect.get_area()
	terrain.scoring_above_eye_cells = 0
	terrain.accessible_cells = 0
	terrain.accessible_above_eye_cells = 0
	terrain.outside_footprint_cells = 0
	for cell in pile.cell_count():
		var coord := pile.cell_coord(cell)
		var center := Vector2(mask.center_mm(coord)) / 1000.0
		var high := pile.height(cell) > eye
		if mask.score_index(coord) >= 0 and high:
			terrain.scoring_above_eye_cells += 1
		if walk.has_point(center) and not station.has_point(center):
			terrain.accessible_cells += 1
			terrain.accessible_above_eye_cells += int(high)
		if pile.depth(cell) > 0 and not Pile.in_footprint(center, pile.recipe_version):
			terrain.outside_footprint_cells += 1
	return terrain

func _blocked_routes(pile: Pile) -> Array[String]:
	var blocked: Array[String] = []
	var fixture := trace.fixture
	var half_width: float = trace.manifest.geometry.clear_corridor_width_m / 2.0
	for route: Array in [fixture.service_route, fixture.lane_route]:
		for index in range(1, route.size()):
			var start := _point_mm(fixture.waypoints_xz_mm[route[index - 1]])
			var end := _point_mm(fixture.waypoints_xz_mm[route[index]])
			if not pile.can_walk_axis(start, end, half_width):
				blocked.append("%s to %s (%.2f m clearance radius)" % [route[index - 1], route[index], half_width])
	# In-game apron, postcard and progression stances in addition to the pinned trace.
	var authored := Pile.SERVICE_WAYPOINTS + [Vector2(4.7, 7.4), Vector2(3.0, 6.4), Vector2(6.35, -5.75), Vector2(-5.7, -2.5)]
	for point: Vector2 in authored:
		if not pile.can_stand_at(point, Route.RADIUS):
			blocked.append(str(point))
	for segment in [[Pile.ENTRY, Vector2(0.0, 6.4)], [Vector2(0.0, 6.4), Pile.STATION_APRON],
			[Vector2(0.0, 6.4), Vector2(0.0, -7.5)], [Vector2(0.0, -5.75), Vector2(6.35, -5.75)],
			[Vector2(0.0, -2.5), Vector2(-5.7, -2.5)]]:
		if not pile.can_walk_axis(segment[0], segment[1], Route.RADIUS):
			blocked.append("%s to %s" % [segment[0], segment[1]])
	return blocked

func _fan_landing(pile: Pile, seed: int) -> Dictionary:
	var field := Field.new()
	field.setup(1, seed)
	var before := field.alive.duplicate()
	field.move_pile()
	var landed := 0
	var conflicts := 0
	var first_conflict := -1
	for id in range(field.pile_begin, field.points.size()):
		var point := field.points[id]
		if field.alive[id] and field.in_lane(point) and point == field.lane_destination(id) and is_zero_approx(field.heights[id]):
			landed += 1
		if pile.height_at(point) > 0.0:
			conflicts += 1
			if first_conflict == -1:
				first_conflict = id
	return {"landed": landed, "conflicts": conflicts, "first_conflict": first_conflict,
		"ids_preserved": before == field.alive and Harness.index_valid(field)}

func _audit_ids(pile: Pile, view: View) -> Dictionary:
	var slots := PackedByteArray()
	slots.resize(pile.initial_count)
	for cell in pile.cell_count():
		for layer in pile.depth(cell):
			var id := pile.id_at(cell, layer)
			if not pile.is_live(id) or slots[id] != 0 or pile.cell_of(id) != cell or pile.layer_of(id) != layer:
				return {"live": pile.live_count, "first_bad_id": id, "bad_slot": [cell, layer]}
			slots[id] = 1
	var instances := view.uploaded_ids()
	for id in instances:
		if not pile.is_live(id) or slots[id] != 1:
			return {"live": pile.live_count, "first_bad_id": id, "bad_instance": true}
		slots[id] = 2
	for id in pile.initial_count:
		if slots[id] != (2 if pile.is_live(id) else 0):
			return {"live": pile.live_count, "first_bad_id": id, "missing": true}
	return {"live": pile.live_count, "instanced": instances.size(), "first_bad_id": null}

func _rect_mm(edges: Array) -> Rect2:
	var low := _point_mm(edges)
	return Rect2(low, Vector2(edges[2], edges[3]) / 1000.0 - low)

func _point_mm(point: Array) -> Vector2:
	return Vector2(point[0], point[1]) / 1000.0
