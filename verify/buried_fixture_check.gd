extends SceneTree
## Static fixture checks and artifact writer. Runs without importing or instantiating the game.

const Trace = preload("res://verify/buried_trace.gd")
const Harness = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/paper_field.gd")

var checks := Harness.new("buried fixture")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not checks.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
			"headless display and Dummy audio"):
		checks.finish(self)
		return
	var trace := Trace.new()
	if checks.check(trace.read_sources("res://verify"), "resolve pinned fixture: " + trace.error):
		check_mask(trace)
		check_routes(trace)
		check_ready_trace(trace)
		check_binding_contract(trace)
		var dir := Harness.arg("artifact-dir")
		if checks.failures == 0 and not dir.is_empty():
			write_artifacts(trace, dir, Harness.arg("freeze-case"))
	checks.finish(self)

func check_mask(trace: Trace) -> void:
	var mask := trace.floor_mask
	var count := 0
	var exact := true
	for z: int in mask.grid.y:
		for x: int in mask.grid.x:
			var cell := Vector2i(x, z)
			var center: Vector2i = mask.center_mm(cell)
			var scored := center.x > -11750 and center.x < 8750 and center.y > -8000 and center.y < 5500
			var index: int = mask.score_index(cell)
			exact = exact and index == (count if scored else -1)
			count += int(scored)
	checks.check(exact and count == 4428 and count * 0.25 * 0.25 == 276.75,
			"all 8,800 dance cells agree with the pinned mask and row-major scoring order")
	checks.check(mask.center_mm(Vector2i(3, 12)) == Vector2i(-11625, -7875)
		and mask.center_mm(Vector2i(84, 65)) == Vector2i(8625, 5375), "fixed first and last scoring centers")
	checks.check(mask.score_index(Vector2i(-1, 12)) == -1 and mask.score_index(Vector2i(100, 12)) == -1,
			"outside-room cells are excluded")
	checks.check(mask.score_index(Vector2i(0, 0)) == -1 and int(count * 0.5) + 1 == 2215
			and ceili(count * 0.15) == 665, "coverage thresholds use the fixed denominator")

func check_routes(trace: Trace) -> void:
	var f := trace.fixture
	var g: Dictionary = trace.manifest.geometry
	var points: Dictionary = f.waypoints_xz_mm
	checks.check(_point(points.return_gate) == _mm(g.dance_gate_xz_m) and _point(points.doorway) == _mm(g.dance_spawn_xz_m)
		and _point(points.station_use) == _mm(g.station_use_xz_m) and _point(f.geometry.station_xz_mm) == _mm(g.dance_station_xz_m),
		"doorway, spawn and station positions match the manifest")
	var walk := _rect(f.geometry.walk_aabb_xz_mm)
	var blocker := _rect(f.geometry.station_blocker_aabb_xz_mm)
	var width := roundi(float(g.clear_corridor_width_m) * 1000.0)
	checks.check(_route_clear(f.service_route, points, walk, blocker, width)
		and f.service_route.front() == "return_gate" and "doorway" in f.service_route
		and f.service_route.back() == "station_use", "gate and spawn connect to station on a 2 m static corridor")
	checks.check(_route_clear(f.lane_route, points, walk, blocker, width)
		and f.lane_route.front() in f.service_route and f.lane_route.back() == "fan_switch",
		"lane and fan switch connect to the service corridor in the static walking area")
	var lane := _rect(f.geometry.fan_lane_aabb_xz_mm)
	var field := Field.new()
	var near := _point(points.lane_near)
	var far := _point(points.lane_far)
	checks.check(lane.encloses(_corridor(near, far, width)) and near.distance_to(far) >= 10000
		and field.in_lane(near / 1000.0) and field.in_lane(far / 1000.0),
		"lane markers fit a 2 m by 10 m strip inside the existing runway envelope")
	var fan := _point(points.fan_switch)
	var station := _point(f.geometry.station_xz_mm)
	checks.check(_point(f.geometry.fan_interact_center_xz_mm).is_equal_approx(Field.FAN_PILE * 1000.0)
		and _stage_xz(trace.stages[6]) == fan and _stage_xz(trace.stages[7]) == _point(points.station_use)
		and fan.distance_to(Field.FAN_PILE * 1000.0) < float(f.geometry.fan_use_radius_mm)
		and fan.distance_to(station) >= float(f.geometry.station_use_radius_mm)
		and fan.distance_to(_point(points.return_gate)) >= float(f.geometry.gate_use_radius_mm)
		and _point(points.station_use).distance_to(station) < float(f.geometry.station_use_radius_mm),
		"fan and unload stances reach the intended interaction without gate/station shadowing")

func check_ready_trace(trace: Trace) -> void:
	var encoded := Trace.encode(trace.trace_record())
	checks.check(trace.resolve() and Trace.encode(trace.trace_record()) == encoded, "repeat resolution is byte-identical")
	var ids := []
	for stage: Trace.Stage in trace.stages:
		ids.append(stage.id)
		var complete := stage.ticks.size() == stage.tick_count
		checks.check(complete if stage.pending.is_empty() else stage.ticks.is_empty(),
			"%s has a complete stream or an explicit pending binding" % stage.id)
	checks.check(ids == Trace.STAGE_IDS and trace.stages[1].tick_count == 210 and Engine.physics_ticks_per_second == 60,
		"all eight stages follow manifest order at 60 physics Hz")
	var idle := trace.stages[0]
	var idle_still := true
	for tick: Trace.Tick in idle.ticks:
		idle_still = idle_still and tick.row() == idle.ticks[0].row() \
			and tick.move == Vector2i.ZERO and not tick.pickup_down and not tick.interact_down
	checks.check(idle_still and idle.eye_mm == Vector3i(0, 1640, 7900), "idle doorway is hands-off")
	var camera := trace.stages[1]
	var heading := idle.ticks[0].look_mdeg.x
	checks.check(camera.eye_mm == idle.eye_mm
		and camera.ticks[0].look_mdeg == Vector2i(wrapi(heading - 35000, -180000, 180000), 0)
		and camera.ticks[104].look_mdeg == Vector2i(wrapi(heading + 35000, -180000, 180000), 30000)
		and _reversed(camera), "doorway look sweeps -35/+35/-35 yaw and 0/+30/0 pitch")
	for index: int in [6, 7]:
		var stage := trace.stages[index]
		checks.check(_only_first_press(stage, false), stage.id + " sends one interact press and release")

func check_binding_contract(source: Trace) -> void:
	# Exercise the unblocked code paths on synthetic geometry and a test-only recipe.
	# These values are never written to the retained benchmark directory.
	var trace := Trace.new()
	trace.manifest = source.manifest
	trace.fixture = source.fixture.duplicate(true)
	trace.floor_mask = source.floor_mask
	var f := trace.fixture
	var sweep_yaw := roundi(rad_to_deg(atan2(1375.0, 2000.0)) * 1000.0)
	var sweep_pitch := roundi(rad_to_deg(atan2(360.0, Vector2(1375.0, 2000.0).length())) * 1000.0)
	f.waypoints_xz_mm.merge({"test_face": [-3500, 1000], "test_top": [3500, 800], "test_sweep": [0, 2000]}, true)
	f.poses.merge({
		"face": {"waypoint": "test_face", "look_yaw_pitch_mdeg": [0, 0]},
		"top": {"waypoint": "test_top", "look_yaw_pitch_mdeg": [0, 48000]},
		"sweep": {"waypoint": "test_sweep", "look_yaw_pitch_mdeg": [sweep_yaw, sweep_pitch]},
	}, true)
	f.targets = {
		"face_hit_xyz_mm": [-3500, 2217, 0], "top_hit_xyz_mm": [3500, 2529, 0],
		"strip_aabb_xz_mm": [-1500, -1000, 1500, 0],
		"sweep_left_hit_xyz_mm": [-1375, 2000, 0], "sweep_right_hit_xyz_mm": [1375, 2000, 0],
	}
	var case_id := "DENSE"
	f.layouts[case_id].initial = null
	f.layouts[case_id].presets = null
	if not checks.check(trace.resolve(), "all eight schedules resolve with test geometry: " + trace.error):
		return
	checks.check(trace.layout_record(case_id).is_empty() and trace.pending(case_id).size() == 9,
		"an unresolved initial recipe or stage preset blocks freezing")
	var face := trace.stages[2]
	var top := trace.stages[3]
	var cut := trace.stages[4]
	var overlap := trace.stages[5]
	checks.check(face.ticks[104].look_mdeg == Vector2i.ZERO and face.ticks[105].look_mdeg == Vector2i(0, 30000),
		"face pitch changes on tick 105")
	checks.check(top.ticks[104].look_mdeg.y == 48000 and top.ticks[105].look_mdeg.y == 47000 and _only_first_press(top, true),
		"top taps hand pickup once and switches from +48 to +47 pitch on tick 105")
	var held := true
	for stage: Trace.Stage in [cut, overlap]:
		for tick: Trace.Tick in stage.ticks:
			held = held and tick.pickup_down and not tick.interact_down and tick.move == Vector2i.ZERO
	checks.check(held and _reversed(cut) and _reversed(overlap) and cut.eye_mm == overlap.eye_mm
		and cut.ticks[0].row() == overlap.ticks[0].row() and cut.ticks[119].row() == overlap.ticks[104].row()
		and cut.ticks[0].look_mdeg.x > 0 and cut.ticks[119].look_mdeg.x < 0,
		"cut and overlap hold vacuum and traverse the same extremes in 120/105 ticks per leg")
	var recipe := {"recipe_id": "test-only", "parameters": {}}
	f.layouts[case_id].initial = recipe
	f.layouts[case_id].presets = {}
	for id: String in Trace.STAGE_IDS:
		f.layouts[case_id].presets[id] = recipe
	check_frozen_roundtrip(source, trace, case_id)
	trace.fixture.targets.top_hit_xyz_mm[1] = 2800
	checks.check(not trace.resolve() and trace.error == "Invalid top hit geometry",
		"reject an unreachable top hit: " + trace.error)

func check_frozen_roundtrip(source: Trace, trace: Trace, case_id: String) -> void:
	var dir := OS.get_temp_dir().path_join("confetti-buried-contract-%d" % OS.get_process_id())
	if not checks.check(DirAccess.make_dir_absolute(dir) == OK, "create isolated trace contract directory"):
		return
	var files := source.sources.duplicate()
	files[Trace.FIXTURE] = Trace.encode(trace.fixture)
	# Resolve the numeric values as parsed from the persisted source, like a real freeze.
	trace.fixture = JSON.parse_string(files[Trace.FIXTURE].get_string_from_utf8())
	var parsed := trace.resolve()
	files[Trace.TRACE] = Trace.encode(trace.trace_record())
	files[Trace.LAYOUT] = Trace.encode(trace.layout_record(case_id))
	var labels := {
		Trace.MANIFEST: "manifest_sha256", Trace.MASK: "floor_mask_sha256", Trace.FIXTURE: "fixture_sha256",
		Trace.TRACE: "trace_sha256", Trace.LAYOUT: "layout_sha256",
	}
	var hashes := {}
	var written := parsed
	for name: String in files:
		hashes[labels[name]] = Trace.sha256(files[name])
		written = _write(dir, name, files[name]) and written
	var ingest := Trace.new()
	if checks.check(written and not ingest.load_frozen(dir, case_id, hashes).is_empty(),
			"driver boundary accepts byte-matched inputs: " + ingest.error):
		var good_hash: String = hashes.layout_sha256
		hashes.layout_sha256 = "0".repeat(64)
		checks.check(ingest.load_frozen(dir, case_id, hashes).is_empty() and ingest.error.ends_with("layout_sha256"),
			"driver rejects a mismatched build digest")
		hashes.layout_sha256 = good_hash
		var altered: PackedByteArray = files[Trace.TRACE].duplicate()
		altered.append(32)
		checks.check(_write(dir, Trace.TRACE, altered) and ingest.load_frozen(dir, case_id, hashes).is_empty()
			and ingest.error.begins_with("Retained trace"), "driver rejects byte changes to a retained trace")
	for name: String in files:
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)

func write_artifacts(trace: Trace, dir: String, case_id: String) -> void:
	var receipt := trace.source_hashes()
	var trace_bytes := Trace.encode(trace.trace_record())
	var files := trace.sources.duplicate()
	if case_id.is_empty():
		receipt["kind"] = "draft"
		receipt["draft_trace_sha256"] = Trace.sha256(trace_bytes)
		receipt["pending"] = {}
		for id: String in Trace.CASE_IDS:
			receipt.pending[id] = Array(trace.pending(id))
		files["buried_trace_draft.json"] = trace_bytes
	else:
		var layout := trace.layout_record(case_id)
		if not checks.check(not layout.is_empty(), "freeze %s bindings: %s" % [case_id, ", ".join(trace.pending(case_id))]):
			return
		var layout_bytes := Trace.encode(layout)
		receipt["kind"] = "frozen"
		receipt["case_id"] = case_id
		receipt["trace_sha256"] = Trace.sha256(trace_bytes)
		receipt["layout_sha256"] = Trace.sha256(layout_bytes)
		files[Trace.TRACE] = trace_bytes
		files[Trace.LAYOUT] = layout_bytes
	for name: String in files:
		if not checks.check(_write(dir, name, files[name]), "retain " + name):
			return
	checks.check(_write(dir, "fixture-receipt.json", Trace.encode(receipt)), "retain fixture receipt")

static func _write(dir: String, filename: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(dir.path_join(filename), FileAccess.WRITE)
	return file != null and file.store_buffer(bytes)

static func _reversed(stage: Trace.Stage) -> bool:
	for index: int in stage.ticks.size() >> 1:
		if stage.ticks[index].row() != stage.ticks[stage.ticks.size() - 1 - index].row():
			return false
	return true

static func _only_first_press(stage: Trace.Stage, pickup: bool) -> bool:
	for index: int in stage.ticks.size():
		var tick := stage.ticks[index]
		if tick.pickup_down != (pickup and index == 0) or tick.interact_down != (not pickup and index == 0):
			return false
	return true

static func _route_clear(ids: Array, points: Dictionary, walk: Rect2, blocker: Rect2, width: int) -> bool:
	if ids.size() < 2:
		return false
	var turn_size := Vector2.ONE * width
	for id: Variant in ids:
		if not points.has(id):
			return false
		var turn := Rect2(_point(points[id]) - turn_size * 0.5, turn_size)
		if not walk.encloses(turn) or blocker.intersects(turn):
			return false
	for index: int in range(1, ids.size()):
		var start := _point(points[ids[index - 1]])
		var end := _point(points[ids[index]])
		if start == end or (start.x != end.x and start.y != end.y):
			return false
		var corridor := _corridor(start, end, width)
		if not walk.encloses(corridor) or blocker.intersects(corridor):
			return false
	return true

static func _corridor(start: Vector2, end: Vector2, width: int) -> Rect2:
	var clearance := Vector2(width / 2.0, 0) if start.x == end.x else Vector2(0, width / 2.0)
	return Rect2(start.min(end) - clearance, (end - start).abs() + 2.0 * clearance)

static func _rect(aabb: Array) -> Rect2:
	var low := _point(aabb)
	return Rect2(low, Vector2(aabb[2], aabb[3]) - low)

static func _point(xz: Array) -> Vector2:
	return Vector2(xz[0], xz[1])

static func _stage_xz(stage: Trace.Stage) -> Vector2:
	return Vector2(stage.eye_mm.x, stage.eye_mm.z)

static func _mm(xz: Array) -> Vector2:
	return Vector2(xz[0] * 1000.0, xz[1] * 1000.0).round()
