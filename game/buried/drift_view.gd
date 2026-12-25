extends "res://game/buried/dense_pilot_view.gd"
## One slot follows each ID, even in flight. Swap-delete only at the intake.
const Drift = preload("res://game/buried/drift.gd")
var _slot := PackedInt32Array()
var _ids := PackedInt32Array()
var _poses: Array[Transform3D] = []
var _styles := PackedColorArray()
var _motion := {}
var flying := 0

func refresh() -> int:
	super.refresh()
	RenderingServer.multimesh_set_custom_aabb(_multimesh, AABB(Vector3(-10,-3,-9), Vector3(20,12,22)))
	_motion.clear()
	flying = 0
	_ids = uploaded_ids()
	_slot.resize(_pilot.initial_count)
	_slot.fill(-1)
	_poses.resize(_pilot.initial_count)
	_styles.resize(_pilot.initial_count)
	for slot in count:
		var id := _ids[slot]
		_slot[id] = slot
		var at := slot * PileView.STRIDE
		_poses[id] = _transform(uploaded, at)
		_styles[id] = Color(uploaded[at+12], uploaded[at+13], uploaded[at+14], uploaded[at+15])
	uploaded.clear()
	return count

func _transform(data: PackedFloat32Array, i: int) -> Transform3D:
	return Transform3D(Vector3(data[i], data[i+4], data[i+8]),
		Vector3(data[i+1], data[i+5], data[i+9]), Vector3(data[i+2], data[i+6], data[i+10]),
		Vector3(data[i+3], data[i+7], data[i+11]))

func _style(id: int, cover: int, fold: float) -> void:
	var color := _styles[id]
	color.a = cover
	color.b = fold
	_styles[id] = color
	RenderingServer.multimesh_instance_set_custom_data(_multimesh, _slot[id], color)

func apply_pull(ids: PackedInt32Array) -> void:
	var drift := _pilot as Drift
	var record := PackedFloat32Array()
	record.resize(PileView.STRIDE)
	for id in ids:
		_motion[id] = [_poses[id], Transform3D.IDENTITY, 0.0, 0.13 + (id % 23) * 0.004, true]
		_style(id, 0, _styles[id].b)
		flying += 1
	for cell: int in drift.changed:
		var n := drift.depth(cell)
		for layer in n:
			var id := drift.piece(cell, layer)
			var cover := n - 1 - layer
			if drift.shifted.has(id):
				drift.write_piece(cell, layer, low, record, 0)
				_motion[id] = [_poses[id], _transform(record, 0), 0.0, 0.12 + (id % 9) * 0.009, false]
				_style(id, cover, record[14])
			elif _styles[id].a != cover:
				_style(id, cover, _styles[id].b)

func animate(delta: float, nozzle: Vector3) -> void:
	for id: int in _motion.keys():
		var move: Array = _motion[id]
		move[2] += delta
		var t := minf(1.0, move[2] / move[3])
		var start: Transform3D = move[0]
		var pose := start
		if move[4]:
			if t >= 1.0:
				_retire(id)
				continue
			var phase := id * 2.4 + 5.0 * t
			pose.origin = start.origin.lerp(nozzle, t*t) + Vector3(cos(phase)*0.12, 0.23 + sin(phase)*0.09, 0) * sin(PI*t)
			pose.basis = Basis(Vector3.RIGHT, t * (3 + id % 5)) * start.basis
		else:
			pose = start.interpolate_with(move[1], t*t)
			pose.origin.y += 0.024 * sin(PI*t)
			if t >= 1.0:
				pose = move[1]
				_motion.erase(id)
		_poses[id] = pose
		RenderingServer.multimesh_instance_set_transform(_multimesh, _slot[id], pose)

func _retire(id: int) -> void:
	_motion.erase(id)
	flying -= 1
	count -= 1
	var slot := _slot[id]
	if slot != count:
		var last := _ids[count]
		_ids[slot] = last
		_slot[last] = slot
		RenderingServer.multimesh_instance_set_transform(_multimesh, slot, _poses[last])
		RenderingServer.multimesh_instance_set_custom_data(_multimesh, slot, _styles[last])
	_slot[id] = -1
	RenderingServer.multimesh_set_visible_instances(_multimesh, count)

func visible_ids() -> PackedInt32Array:
	return _ids.slice(0, count)
