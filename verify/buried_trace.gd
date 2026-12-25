extends RefCounted
## Shared by the offline resolver and the future packaged benchmark driver.
## Controls are addressed by physics tick, beginning at zero for each stage.

const FloorMask = preload("res://verify/buried_floor_mask.gd")
const MANIFEST := "buried-benchmark-manifest.json"
const MASK := "buried_floor_mask.json"
const FIXTURE := "buried_fixture.json"
const TRACE := "buried_trace.json"
const LAYOUT := "buried_layout.json"
const STAGE_IDS := ["idle", "camera", "face", "top", "cut", "overlap", "fan", "unload"]
const DURATIONS := [210, 210, 210, 210, 240, 210, 228, 210]
const POSE_IDS := ["doorway", "doorway", "face", "top", "sweep", "sweep", "fan_switch", "station_use"]
const CASE_IDS := ["DENSE", "STRESS_50K", "STRETCH_100K"]

class Tick:
	var look_mdeg := Vector2i.ZERO
	var move := Vector2i.ZERO # Local right/back, in thousandths of a full input axis.
	var pickup_down := false
	var interact_down := false

	func row() -> Array:
		return [look_mdeg.x, look_mdeg.y, move.x, move.y, pickup_down, interact_down]

class Stage:
	var id: String
	var tick_count: int
	var eye_mm: Vector3i
	var ticks: Array[Tick] = []
	var pending: String

	func record() -> Dictionary:
		var commands := []
		for tick: Tick in ticks:
			commands.append(tick.row())
		return {
			"id": id, "tick_count": tick_count, "pending": pending,
			"eye_xyz_mm": [eye_mm.x, eye_mm.y, eye_mm.z] if pending.is_empty() else null,
			"commands": commands,
		}

var manifest: Dictionary
var fixture: Dictionary
var floor_mask: FloorMask
var stages: Array[Stage] = []
var sources: Dictionary
var error := ""

func read_sources(base: String) -> bool:
	error = ""
	for filename: String in [MANIFEST, FIXTURE, MASK]:
		var bytes := FileAccess.get_file_as_bytes(base.path_join(filename))
		var data: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if not data is Dictionary:
			return _fail("Expected a JSON object at " + base.path_join(filename))
		sources[filename] = bytes
		match filename:
			MANIFEST: manifest = data
			FIXTURE: fixture = data
			MASK:
				if not manifest.get("geometry") is Dictionary:
					return _fail("Missing manifest geometry.")
				floor_mask = FloorMask.from_data(data, manifest.geometry)
				if floor_mask == null:
					return _fail("Scoring floor mask differs from the pinned geometry.")
	return resolve()

func resolve() -> bool:
	stages.clear()
	error = ""
	var trace: Variant = manifest.get("trace")
	var seeds: Variant = manifest.get("seeds")
	if manifest.get("version") != 1 or not trace is Dictionary or not seeds is Dictionary \
			or not trace.get("stages") is Dictionary or trace.stages.keys() != STAGE_IDS \
			or trace.get("id") != "buried-venue-v1" or trace.get("physics_hz") != 60 \
			or fixture.get("version") != 1 or fixture.get("trace_id") != trace.id \
			or fixture.get("seed") != seeds.get("rendered"):
		return _fail("Unexpected fixture version, seed or manifest trace.")
	for key: String in ["geometry", "poses", "waypoints_xz_mm", "targets", "layouts", "stage_preconditions"]:
		if not fixture.get(key) is Dictionary:
			return _fail("Missing fixture field " + key)
	for key: String in ["service_route", "lane_route"]:
		if not fixture.get(key) is Array:
			return _fail("Missing fixture field " + key)
		for waypoint_id: Variant in fixture[key]:
			if not waypoint_id is String or not fixture.waypoints_xz_mm.has(waypoint_id):
				return _fail("Invalid waypoint in " + key)
	for waypoint_id: String in fixture.waypoints_xz_mm:
		if not FloorMask.integers(fixture.waypoints_xz_mm[waypoint_id], 2):
			return _fail("Invalid X/Z waypoint " + waypoint_id)
	if manifest.geometry.get("camera_eye_m") != 1.64 or manifest.geometry.get("layer_height_m") != 0.12 \
			or manifest.geometry.get("max_layers") != 22:
		return _fail("Unexpected eye or layer heights.")
	if not manifest.get("cases") is Dictionary or fixture.layouts.size() != CASE_IDS.size():
		return _fail("Unexpected benchmark cases.")
	for case_id: String in CASE_IDS:
		var source: Variant = manifest.cases.get(case_id)
		var layout: Variant = fixture.layouts.get(case_id)
		if not source is Dictionary or not layout is Dictionary or layout.get("pieces") != source.get("pieces"):
			return _fail("Unexpected piece count for " + case_id)
		if not layout.has("initial") or not layout.has("presets") \
				or (layout.initial != null and not _recipe(layout.initial)) \
				or (layout.presets != null and not layout.presets is Dictionary):
			return _fail("Invalid layout recipe or preset table for " + case_id)
		if layout.presets is Dictionary:
			for preset_id: Variant in layout.presets:
				var preset: Variant = layout.presets[preset_id]
				if preset_id not in STAGE_IDS or (preset != null and not _recipe(preset)):
					return _fail("Invalid stage preset for %s/%s" % [case_id, preset_id])
	for index: int in STAGE_IDS.size():
		var id: String = STAGE_IDS[index]
		var pinned: Variant = trace.stages[id]
		if not pinned is Dictionary or pinned.get("ticks") != DURATIONS[index] \
				or not fixture.stage_preconditions.get(id) is String or fixture.stage_preconditions[id].is_empty():
			return _fail("Unexpected timing or missing precondition for " + id)
		var stage := _resolve_stage(id, DURATIONS[index], POSE_IDS[index])
		if stage == null:
			stages.clear()
			return false
		stages.append(stage)
	return true

func _resolve_stage(id: String, count: int, pose_id: String) -> Stage:
	var stage := Stage.new()
	stage.id = id
	stage.tick_count = count
	var pose: Variant = fixture.poses.get(pose_id)
	if pose == null and pose_id in ["face", "top", "sweep"]:
		stage.pending = "V1 " + pose_id + " pose and live surface binding"
		return stage
	if not pose is Dictionary or not pose.get("waypoint") is String \
			or not FloorMask.integers(pose.get("look_yaw_pitch_mdeg"), 2):
		_fail("Invalid pose for " + id)
		return null
	if pose_id in ["doorway", "fan_switch", "station_use"] and pose.waypoint != pose_id:
		_fail("Changed the fixed waypoint for " + id)
		return null
	var waypoint: Variant = fixture.waypoints_xz_mm.get(pose.waypoint)
	if not FloorMask.integers(waypoint, 2) or not _clear(FloorMask.pair(waypoint)):
		_fail("Pose is outside the static walking area for " + id)
		return null
	var eye_y := roundi(float(manifest.geometry.camera_eye_m) * 1000.0)
	stage.eye_mm = Vector3i(int(waypoint[0]), eye_y, int(waypoint[1]))
	var look := FloorMask.pair(pose.look_yaw_pitch_mdeg)
	if look.x < -180000 or look.x >= 180000 or look.y < -86500 or look.y > 48000:
		_fail("Pose look exceeds yaw or pitch limits for " + id)
		return null
	var sweep_end := look
	match id:
		"face", "top":
			var target_look := Vector2i(look.x, 30000 if id == "face" else 48000)
			var target := _hit_look(id + "_hit_xyz_mm", stage.eye_mm, 3800 if id == "face" else 2750)
			if look.y != (0 if id == "face" else 48000) or not _look_matches(target, target_look):
				_fail("Invalid " + id + " hit geometry")
				return null
		"cut", "overlap":
			var left := _hit_look("sweep_left_hit_xyz_mm", stage.eye_mm, 3800)
			var right := _hit_look("sweep_right_hit_xyz_mm", stage.eye_mm, 3800)
			if not _look_matches(left, look) or right.is_empty() or not _strip_face(stage.eye_mm):
				_fail("Invalid sweep reach, pose or 1 x 3 m strip face")
				return null
			sweep_end = FloorMask.pair(right)
	for index: int in count:
		var tick := Tick.new()
		tick.look_mdeg = look
		match id:
			"camera":
				tick.look_mdeg = _there_and_back(Vector2i(look.x - 35000, 0), Vector2i(look.x + 35000, 30000), index, count)
			"face":
				tick.look_mdeg.y = 30000 if index >= 105 else 0
			"top":
				tick.look_mdeg.y = 47000 if index >= 105 else 48000
				tick.pickup_down = index == 0
			"cut", "overlap":
				tick.look_mdeg = _there_and_back(look, sweep_end, index, count)
				tick.pickup_down = true
				if not _sweep_on_face(stage.eye_mm, tick.look_mdeg):
					_fail("Sweep ray leaves the reachable strip face at %s/%d" % [id, index])
					return null
			"fan", "unload":
				tick.interact_down = index == 0
		stage.ticks.append(tick)
	return stage

func _clear(xz: Vector2i) -> bool:
	var bounds: Variant = fixture.geometry.get("walk_aabb_xz_mm")
	var blocker: Variant = fixture.geometry.get("station_blocker_aabb_xz_mm")
	return FloorMask.integers(bounds, 4) and FloorMask.integers(blocker, 4) \
		and _rect(bounds).has_point(xz) and not _rect(blocker).has_point(xz)

func _hit_look(key: String, eye: Vector3i, reach_mm: float) -> Array:
	var target: Variant = fixture.targets.get(key)
	if not FloorMask.integers(target, 3):
		return []
	var hit := Vector3i(int(target[0]), int(target[1]), int(target[2]))
	var delta := Vector3(hit - eye)
	var horizontal := Vector2(delta.x, delta.z).length()
	var max_height := float(manifest.geometry.layer_height_m) * float(manifest.geometry.max_layers) * 1000.0
	var scoring_bounds: Array = manifest.geometry.scoring_aabb_xz_m
	var scoring := Rect2(Vector2(scoring_bounds[0], scoring_bounds[1]),
			Vector2(scoring_bounds[2] - scoring_bounds[0], scoring_bounds[3] - scoring_bounds[1]))
	if horizontal <= 0.0 or horizontal > reach_mm or hit.y <= 0 or hit.y > max_height \
			or not scoring.has_point(Vector2(hit.x, hit.z) / 1000.0):
		return []
	var yaw := wrapi(roundi(rad_to_deg(atan2(-delta.x, -delta.z)) * 1000.0), -180000, 180000)
	var pitch := roundi(rad_to_deg(atan2(delta.y, horizontal)) * 1000.0)
	return [yaw, pitch] if pitch >= -86500 and pitch <= 48128 else []

func _strip_face(eye: Vector3i) -> bool:
	var strip: Variant = fixture.targets.get("strip_aabb_xz_mm")
	if not FloorMask.integers(strip, 4):
		return false
	var area := _rect(strip)
	var left: Array = fixture.targets.sweep_left_hit_xyz_mm
	var right: Array = fixture.targets.sweep_right_hit_xyz_mm
	var score: Rect2i = floor_mask.scoring_rect
	var score_low: Vector2i = floor_mask.origin_mm + score.position * floor_mask.cell_mm
	var score_area := Rect2i(score_low, score.size * floor_mask.cell_mm)
	if not score_area.encloses(area):
		return false
	if area.size == Vector2i(3000, 1000):
		var face_z := int(left[2])
		return face_z == int(right[2]) and (eye.z < area.position.y and face_z == area.position.y \
				or eye.z > area.end.y and face_z == area.end.y) \
			and _spans_face(int(left[0]), int(right[0]), area.position.x, area.end.x, eye.z > face_z)
	if area.size == Vector2i(1000, 3000):
		var face_x := int(left[0])
		return face_x == int(right[0]) and (eye.x < area.position.x and face_x == area.position.x \
				or eye.x > area.end.x and face_x == area.end.x) \
			and _spans_face(int(left[2]), int(right[2]), area.position.y, area.end.y, eye.x < face_x)
	return false

static func _spans_face(left: int, right: int, low: int, high: int, increasing: bool) -> bool:
	return increasing == (left < right) and mini(left, right) >= low and mini(left, right) < low + 250 \
		and maxi(left, right) <= high and maxi(left, right) > high - 250

func _sweep_on_face(eye: Vector3i, look: Vector2i) -> bool:
	var area := _rect(fixture.targets.strip_aabb_xz_mm)
	var edge: Array = fixture.targets.sweep_left_hit_xyz_mm
	var yaw := deg_to_rad(look.x / 1000.0)
	var pitch := deg_to_rad(look.y / 1000.0)
	var horizontal := Vector2(-sin(yaw), -cos(yaw))
	var along_x := area.size.x > area.size.y
	var toward := horizontal.y if along_x else horizontal.x
	if absf(toward) < 0.00001:
		return false
	var reach := (float(edge[2]) - eye.z) / toward if along_x else (float(edge[0]) - eye.x) / toward
	var across := eye.x + horizontal.x * reach if along_x else eye.z + horizontal.y * reach
	var low := area.position.x if along_x else area.position.y
	var high := area.end.x if along_x else area.end.y
	var height := eye.y + tan(pitch) * reach
	return reach > 0.0 and reach <= 3800.0 and across >= low and across <= high and height > 0.0 and height <= 2640.0

static func _look_matches(hit_look: Array, intended: Vector2i) -> bool:
	# Allow target coordinates rounded to a millimeter; retain the exact commanded angles.
	return not hit_look.is_empty() and absi(wrapi(int(hit_look[0]) - intended.x, -180000, 180000)) <= 100 \
		and absi(int(hit_look[1]) - intended.y) <= 100

static func _there_and_back(left: Vector2i, right: Vector2i, tick: int, count: int) -> Vector2i:
	var leg := count >> 1
	var sample := tick if tick < leg else count - 1 - tick
	var fraction := sample / float(leg - 1)
	var yaw_delta := wrapi(right.x - left.x, -180000, 180000)
	return Vector2i(wrapi(left.x + roundi(yaw_delta * fraction), -180000, 180000),
			roundi(lerpf(left.y, right.y, fraction)))

static func _rect(edges: Array) -> Rect2i:
	var low := Vector2i(int(edges[0]), int(edges[1]))
	return Rect2i(low, Vector2i(int(edges[2]), int(edges[3])) - low)

static func _recipe(value: Variant) -> bool:
	return value is Dictionary and value.get("recipe_id") is String \
		and not value.recipe_id.is_empty() and value.get("parameters") is Dictionary

func trace_record() -> Dictionary:
	var records := []
	for stage: Stage in stages:
		records.append(stage.record())
	var waypoints := {}
	for id: String in fixture.waypoints_xz_mm:
		var xz: Array = fixture.waypoints_xz_mm[id]
		waypoints[id] = [int(xz[0]), 0, int(xz[1])]
	return {
		"version": 1, "trace_id": fixture.trace_id, "physics_hz": 60,
		"command_columns": ["yaw_mdeg", "pitch_mdeg", "right_permille", "back_permille", "pickup_down", "interact_down"],
		"stages": records, "waypoints_xyz_mm": waypoints, "targets": fixture.targets,
		"service_route": fixture.service_route, "lane_route": fixture.lane_route,
	}

func pending(case_id: String) -> PackedStringArray:
	var missing := PackedStringArray()
	for stage: Stage in stages:
		if not stage.pending.is_empty():
			missing.append(stage.id + ": " + stage.pending)
	if case_id not in CASE_IDS:
		missing.append("Unknown case " + case_id)
		return missing
	var layout: Dictionary = fixture.layouts[case_id]
	if layout.initial == null:
		missing.append(case_id + "/initial: V1 layout recipe")
	for id: String in STAGE_IDS:
		if layout.presets == null or layout.presets.get(id) == null:
			missing.append(case_id + "/" + id + ": V1 stage preset")
	return missing

func layout_record(case_id: String) -> Dictionary:
	if not error.is_empty() or stages.size() != STAGE_IDS.size() or not pending(case_id).is_empty():
		return {}
	var layout: Dictionary = fixture.layouts[case_id]
	var presets := []
	for stage: Stage in stages:
		presets.append({"id": stage.id, "eye_xyz_mm": [stage.eye_mm.x, stage.eye_mm.y, stage.eye_mm.z],
				"look_yaw_pitch_mdeg": [stage.ticks[0].look_mdeg.x, stage.ticks[0].look_mdeg.y],
				"precondition": fixture.stage_preconditions[stage.id], "recipe": layout.presets[stage.id]})
	return {
		"version": 1, "case_id": case_id, "seed": fixture.seed, "pieces": layout.pieces,
		"initial": layout.initial, "stage_presets": presets, "geometry": fixture.geometry,
		"waypoints_xz_mm": fixture.waypoints_xz_mm, "service_route": fixture.service_route,
		"lane_route": fixture.lane_route, "targets": fixture.targets,
	}

## Call from the packaged main-scene benchmark entry before touching gameplay state.
## Return the verified layout recipe. Typed stages come from the byte-matched trace.
func load_frozen(directory: String, case_id: String, expected: Dictionary) -> Dictionary:
	if not read_sources(directory):
		return {}
	var layout := layout_record(case_id)
	if layout.is_empty():
		_fail("Unbound benchmark inputs: " + ", ".join(pending(case_id)))
		return {}
	var trace_bytes := FileAccess.get_file_as_bytes(directory.path_join(TRACE))
	var layout_bytes := FileAccess.get_file_as_bytes(directory.path_join(LAYOUT))
	if trace_bytes != encode(trace_record()) or layout_bytes != encode(layout):
		_fail("Retained trace or layout differs from the resolved fixture.")
		return {}
	var hashes := source_hashes()
	hashes.trace_sha256 = sha256(trace_bytes)
	hashes.layout_sha256 = sha256(layout_bytes)
	for key: String in hashes:
		if expected.get(key) != hashes[key]:
			_fail("Benchmark input digest mismatch: " + key)
			return {}
	return layout

func source_hashes() -> Dictionary:
	return {
		"manifest_sha256": sha256(sources[MANIFEST]),
		"floor_mask_sha256": sha256(sources[MASK]),
		"fixture_sha256": sha256(sources[FIXTURE]),
	}

static func encode(record: Dictionary) -> PackedByteArray:
	return (JSON.stringify(record, "", true, true) + "\n").to_utf8_buffer()

static func sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

func _fail(message: String) -> bool:
	error = message
	return false
