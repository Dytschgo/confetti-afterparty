extends SceneTree

const Field = preload("res://game/buried/layer_field.gd")
const View = preload("res://game/buried/bank_view.gd")
const Demo = preload("res://game/buried/bank_prototype.gd")
const Scene = preload("res://game/buried/bank_prototype.tscn")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not _check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy", "headless display and dummy audio"):
		quit(1)
		return
	_layer_field()
	_view_boundaries()
	_view_caps()
	var normal := _cut(false)
	var low := _cut(true)
	_check(normal.trace == low.trace and normal.mask == low.mask, "preset-independent deterministic cut and ID mask")
	if "--negative-buried" in OS.get_cmdline_user_args() and not normal.trace.is_empty():
		_record(normal.trace[0], normal.taken, normal.trace)
	print(JSON.stringify({"case": "buried_bank", "status": "pass" if _failures == 0 else "fail",
		"failures": _failures, "removed": normal.trace.size(), "initial_ids": normal.initial_count,
		"covered_cells": Demo.BANK_SIZE * Demo.BANK_SIZE, "above_eye_cells": normal.above_eye,
		"normal_visible_initial": normal.visible, "low_visible_initial": low.visible,
		"recipe_payload_bytes": normal.recipe_bytes, "crest_m": Demo.CREST, "driver": AudioServer.get_driver_name()}))
	quit(0 if _failures == 0 else 1)

func _layer_field() -> void:
	var field := Field.new()
	var origin := Vector3(-1.25, 0.50, 3.0)
	_check(not field.setup({Vector2i.ZERO: 23}, origin, 200), "reject invalid depth")
	var cell := Vector2i.ZERO
	var recipe := {Vector2i(1, 0): 1, cell: 22, Vector2i(-3, 1): 2, Vector2i(2, 0): 0}
	_check(field.setup(recipe, origin, 200), "load sparse 22-layer recipe")
	var other := Field.new()
	_check(other.setup({cell: 22, Vector2i(-3, 1): 2, Vector2i(1, 0): 1}, origin, 200), "load reordered equivalent recipe")
	_check(field.id_at(cell, 21) == 221 and other.id_at(cell, 21) == 221 and field.initial_count == 25,
		"canonical IDs ignore insertion order and empty columns")
	_check(field.chunk_at(Vector2i(-1, -8)) == Vector2i(-1, -1), "negative cells map to their signed chunks")
	var from := origin + Vector3(0.125, 0.18, -1.0)
	var first := field.aim(from, Vector3.BACK, 2.75)
	_check(first.id == 201 and first.normal == Vector3i.FORWARD and first.layer == 1, "side ray enters lower exposed slot")
	_check(field.aim(from, Vector3.BACK, 0.9).id == -1, "reject out-of-reach paper")
	_check(field.aim(from, Vector3.BACK, 1.0).id == 201, "accept paper at the reach limit")
	_check(field.aim(origin + Vector3(0.125, 0.02, 0.125), Vector3.RIGHT, 2.75).id == -1,
		"reject ray starting inside live paper")
	_check(field.aim(origin + Vector3(0.125, -0.25, 0.125), Vector3.UP, 2.75).id == -1,
		"reject floor underside")
	var down := field.aim(origin + Vector3(0.125, 4.0, 0.125), Vector3.DOWN, 2.75)
	_check(down.id == 221 and down.normal == Vector3i.UP and is_equal_approx(down.position.y, origin.y + Field.MAX_HEIGHT),
		"vertical ray hits clipped 22nd layer at the exact crest")
	_check(field.take(first) == 201 and field.take(first) == -1 and not field.is_live(201), "side collection is exact once")
	_check(field.take(down) == -1 and field.id_at(cell, 0) == 200 and field.id_at(cell, 1) == 202 and field.id_at(cell, 20) == 221,
		"support repacks in ID order and stale hits cannot remove shifted slots")
	var from_above := origin + Vector3(0.125, 4.0, 0.125)
	for expected in range(221, 201, -1):
		_check(field.take(field.aim(from_above, Vector3.DOWN, 2.75)) == expected, "remaining column is reachable from its top")
	_check(field.take(field.aim(from_above, Vector3.DOWN, 2.75)) == 200 and field.aim(from_above, Vector3.DOWN, 2.75).id == -1,
		"complete clear reaches the floor with no residual hit")

	var sparse := Field.new()
	_check(sparse.setup({Vector2i(0, 3): 1, Vector2i(90, 0): 1}, Vector3.ZERO), "sparse traversal fixture")
	var limited := sparse.aim(Vector3(0.125, 0.06, 0.125), Vector3.RIGHT, 30.0)
	_check(limited.id == -1 and limited.steps == Field.RAY_STEPS, "long sparse aim stops at 64 visits")
	var corner := sparse.aim(Vector3(22.0, 0.06, -0.5), Vector3(1.0, 0.0, 1.0), 2.75)
	_check(corner.id == 0 and corner.normal in Field.SIDES, "simultaneous X/Z crossing finds a real exposed face")
	var crossing := Field.new()
	_check(crossing.setup({Vector2i.ZERO: 3}, Vector3.ZERO), "swept collision fixture")
	_check(crossing.can_stand_at(Vector2(-0.3, 0.125), Demo.PLAYER_RADIUS) and crossing.can_stand_at(Vector2(0.6, 0.125), Demo.PLAYER_RADIUS),
		"both sides of solid column are clear")
	_check(not crossing.can_walk_axis(Vector2(-0.3, 0.125), Vector2(0.6, 0.125), Demo.PLAYER_RADIUS),
		"swept clearance cannot cross a blocked cell between clear endpoints")

func _view_boundaries() -> void:
	var field := Field.new()
	_check(field.setup({Vector2i(7, 0): 2, Vector2i(8, 0): 1, Vector2i(16, 0): 1}, Vector3.ZERO), "chunk boundary layout")
	var view := View.new()
	root.add_child(view)
	view.setup(field)
	_check(view.remesh_pending() == 2 and view.remesh_pending() == 1 and view.remesh_pending() == 0, "two-chunk remesh budget defers extra work")
	var hit := field.aim(Vector3(2.125, 2.0, 0.125), Vector3.DOWN, Demo.HAND_REACH)
	_check(field.take(hit) == 2, "collect single column touching adjacent chunk")
	_check(view.remesh_pending() == 2 and view.remesh_pending() == 0, "boundary cut remeshes both affected chunks")
	_check(2 not in view.sample_ids(), "removed ID drops from folded surface")
	var bodies := 0
	for child in view.get_children():
		if child is MeshInstance3D and child.mesh != null:
			bodies += 1
	_check(bodies == 2, "empty chunk removes its solid body mesh")
	view.free()

func _view_caps() -> void:
	var field := Field.new()
	var layout := {}
	for z in Field.CHUNK_SIZE:
		for x in 10 * Field.CHUNK_SIZE:
			layout[Vector2i(x, z)] = Field.MAX_LAYERS
	_check(field.setup(layout, Vector3.ZERO) and field.initial_count > View.NORMAL_CAP, "over-cap allocation fixture")
	for low in [false, true]:
		var view := View.new()
		root.add_child(view)
		view.setup(field, low)
		var allocated := 0
		for child in view.get_children():
			if child is MultiMeshInstance3D:
				allocated += child.multimesh.instance_count
		_check(allocated == (View.LOW_CAP if low else View.NORMAL_CAP), "chunk allocations sum to the preset cap")
		view.free()

func _cut(low: bool) -> Dictionary:
	var demo: Demo = Scene.instantiate()
	demo.low = low
	root.add_child(demo)
	_drain(demo.bank)
	var field := demo.field
	var trace := PackedInt32Array()
	var taken := {}
	var initial_visible := demo.bank.sample_ids()
	var above_eye := 0
	var crest := 0.0
	for cell in field.cells():
		crest = maxf(crest, field.height(cell))
		above_eye += int(field.height(cell) > Demo.CAMERA_HEIGHT)
	_check(field.cells().size() == 576 and above_eye >= 87 and is_equal_approx(crest, 2.3), "6-by-6 bank with 2.30 m crest and above-eye coverage")
	_check(is_equal_approx(demo.camera.position.y, Demo.CAMERA_HEIGHT), "standing camera height")
	_check(initial_visible.size() > field.cells().size() and initial_visible.size() < field.live_count, "sparse folds sample the top and outer sides")
	_check(initial_visible.size() <= (View.LOW_CAP if low else View.NORMAL_CAP), "visible paper cap")
	_check(field.recipe_bytes() <= 32 * field.initial_count, "compact authoritative recipe and mask payload")
	for move in 25:
		demo.move_player(Vector2(0.0, 0.05))
	_check(demo.player_position().y < -Demo.PLAYER_RADIUS and demo.player_position().y > -0.38,
		"standing player advances up to the bank clearance boundary")
	_move(demo, Demo.START)
	demo.set_look(PI, deg_to_rad(30.0))
	var first := demo.inspect_in_view()
	_check(first.id >= 0 and first.normal == Vector3i.FORWARD and first.position.y > Demo.CAMERA_HEIGHT and Demo.CUT.has_point(first.cell),
		"standing player hits visible face at +30 degrees")
	var start_height := field.height(first.cell)
	var first_batch := demo.strip_in_view()
	_check(not first_batch.is_empty() and first_batch.size() <= Demo.PULSE_COUNT and first_batch[0] == first.id,
		"normal vacuum pulse strips the aimed face")
	for id in first_batch:
		_record(id, taken, trace)
	_check(field.height(first.cell) < start_height, "side strip progressively lowers the column")

	var first_center := field.cell_corner(first.cell) + Vector3(0.125, 0.0, 0.125)
	_move(demo, Vector2(first_center.x, Demo.START.y))
	for tick in Field.MAX_LAYERS:
		if field.height(first.cell) <= 1.2:
			break
		_strip_cell(demo, first.cell, taken, trace)
	_look_at(demo, first_center + Vector3.UP * field.height(first.cell))
	var top := demo.inspect_in_view()
	_check(top.id >= 0 and top.cell == first.cell and top.normal == Vector3i.UP,
		"standing player aims down at the newly exposed top")
	var top_batch := demo.strip_in_view(1)
	if _check(top_batch.size() == 1 and top_batch[0] == top.id, "top strip consumes the observed stable ID"):
		_record(top_batch[0], taken, trace)

	for z in range(Demo.CUT.position.y, Demo.CUT.end.y):
		_move(demo, Vector2(0.0, z * Field.CELL_SIZE - 0.52))
		for x in range(Demo.CUT.position.x, Demo.CUT.end.x):
			var cell := Vector2i(x, z)
			for layer in field.depth(cell):
				if not _strip_cell(demo, cell, taken, trace):
					break
			_check(field.height(cell) <= 0.02, "directed cut reaches tile at %s" % cell)
	_drain(demo.bank)
	_check(_mesh_opens_cut(demo), "solid body triangles leave the full cut open to tile")
	_move(demo, Vector2(0.0, 2.70))
	_move(demo, Demo.START)
	_check(field.live_count + taken.size() == field.initial_count, "world and collected counts conserve total")
	var surviving := {}
	for cell in field.cells():
		if not Demo.CUT.has_point(cell):
			_check(field.depth(cell) == field.initial_depth(cell), "undisturbed column outside cut at %s" % cell)
		for layer in field.depth(cell):
			var id := field.id_at(cell, layer)
			_check(field.is_live(id) and not taken.has(id) and not surviving.has(id), "supported world IDs are unique and disjoint")
			surviving[id] = true
	for id in range(field.first_id, field.first_id + field.initial_count):
		_check(surviving.has(id) != taken.has(id) and field.is_live(id) == surviving.has(id), "world and picked sets exactly partition initial IDs")
	var sampled := {}
	for id in demo.bank.sample_ids():
		_check(surviving.has(id) and not sampled.has(id), "folds reference unique live IDs after rebuilding")
		sampled[id] = true
	var result := {"trace": trace, "mask": field.spent_mask(), "taken": taken, "above_eye": above_eye,
		"initial_count": field.initial_count, "visible": initial_visible.size(), "recipe_bytes": field.recipe_bytes()}
	demo.free()
	return result

func _strip_cell(demo: Demo, cell: Vector2i, taken: Dictionary, trace: PackedInt32Array) -> bool:
	var depth := demo.field.depth(cell)
	var target := demo.field.cell_corner(cell) + Vector3(0.125, minf(0.18, demo.field.height(cell) * 0.5), 0.003)
	_look_at(demo, target)
	var hit := demo.inspect_in_view()
	if not _check(hit.id >= 0 and hit.cell == cell and hit.steps <= Field.RAY_STEPS, "standing aim reaches cell %s at depth %d" % [cell, depth]):
		return false
	var removed := demo.strip_in_view(1)
	if not _check(removed.size() == 1 and removed[0] == hit.id and demo.field.depth(cell) == depth - 1, "pickup lowers the intended column once"):
		return false
	_record(removed[0], taken, trace)
	return true

func _mesh_opens_cut(demo: Demo) -> bool:
	var corner := demo.field.cell_corner(Demo.CUT.position)
	var size := Vector2(Demo.CUT.size) * Field.CELL_SIZE
	var inside := Rect2(Vector2(corner.x, corner.z), size).grow(-0.001)
	var triangles := 0
	for child in demo.bank.get_children():
		if child is not MeshInstance3D or child.mesh == null:
			continue
		var vertices: PackedVector3Array = child.mesh.get_faces()
		for i in range(0, vertices.size(), 3):
			var a := vertices[i]
			var b := vertices[i + 1]
			var c := vertices[i + 2]
			var center := (a + b + c) / 3.0
			if inside.has_point(Vector2(center.x, center.z)):
				return false
			var normal := (c - a).cross(b - a).normalized()
			if _inside_body(demo.field, center + normal * 0.002) or not _inside_body(demo.field, center - normal * 0.002):
				return false
			triangles += 1
	return triangles > 0 and demo.has_node("TileFloor")

func _inside_body(field: Field, point: Vector3) -> bool:
	var local := point - field.origin
	var cell := Vector2i((Vector2(local.x, local.z) / Field.CELL_SIZE).floor())
	return local.y > 0.0 and local.y < field.height(cell)

func _move(demo: Demo, target: Vector2) -> void:
	var steps := ceili(demo.player_position().distance_to(target) / 0.055) + 2
	for step in steps:
		demo.move_player((target - demo.player_position()).limit_length(0.055))
	_check(demo.player_position().distance_to(target) < 0.002, "standing route reaches %s" % target)

func _look_at(demo: Demo, target: Vector3) -> void:
	var vector := target - demo.camera.global_position
	demo.set_look(atan2(-vector.x, -vector.z), atan2(vector.y, Vector2(vector.x, vector.z).length()))

func _drain(view: View) -> void:
	# Nine prototype chunks, two rebuilds per call.
	for batch in 5:
		view.remesh_pending()
	_check(view.remesh_pending() == 0, "prototype remesh queue drains within five batches")

func _record(id: int, taken: Dictionary, trace: PackedInt32Array) -> void:
	_check(not taken.has(id), "duplicate pickup %d" % id)
	taken[id] = true
	trace.append(id)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % message)
	return condition
