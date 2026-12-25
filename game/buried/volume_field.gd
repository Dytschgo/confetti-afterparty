@abstract
extends RefCounted

signal column_changed(cell: Vector2i)
signal pieces_taken(ids: PackedInt32Array)

const CELL_SIZE := 0.25
const LAYER_HEIGHT := 0.12
const MAX_LAYERS := 22
const MAX_HEIGHT := 2.60
const CHUNK_SIZE := 8
const RAY_STEPS := 64
const WALK_HEIGHT := 0.30
const SIDES := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const GRID_SCALE := Vector3(CELL_SIZE, LAYER_HEIGHT, CELL_SIZE)
const RAY_EPSILON := 0.00001

class Hit:
	var id := -1
	var cell := Vector2i.ZERO
	var layer := -1
	var normal := Vector3i.ZERO
	var position := Vector3.ZERO
	var steps := 0

var origin := Vector3.ZERO
var initial_count := 0
var live_count := 0
var _height_limit := MAX_HEIGHT
var _coordinates := PackedInt32Array()
var _depths := PackedByteArray()
var _index := {}
var _live_depths := PackedByteArray()
var _bounds := Rect2i()

@abstract func id_at(cell: Vector2i, layer: int) -> int
@abstract func is_live(id: int) -> bool

func _set_columns(layout: Dictionary, world_origin: Vector3, height_limit: float) -> void:
	var ordered: Array[Vector2i] = []
	for cell: Vector2i in layout:
		if layout[cell] > 0:
			ordered.append(cell)
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.y == b.y else a.y < b.y)
	origin = world_origin
	_height_limit = height_limit
	for cell in ordered:
		_index[cell] = _depths.size()
		_coordinates.append(cell.x)
		_coordinates.append(cell.y)
		_depths.append(layout[cell])
		var footprint := Rect2i(cell, Vector2i.ONE)
		_bounds = footprint if _bounds.size == Vector2i.ZERO else _bounds.merge(footprint)
	_live_depths = _depths.duplicate()

func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for index in _depths.size():
		result.append(Vector2i(_coordinates[2 * index], _coordinates[2 * index + 1]))
	return result

func chunk_at(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CHUNK_SIZE), floori(float(cell.y) / CHUNK_SIZE))

func initial_depth(cell: Vector2i) -> int:
	var index: int = _index.get(cell, -1)
	return _depths[index] if index >= 0 else 0

func depth(cell: Vector2i) -> int:
	var index: int = _index.get(cell, -1)
	return _live_depths[index] if index >= 0 else 0

func elevation(depth_value: int) -> float:
	return minf(depth_value * LAYER_HEIGHT, _height_limit)

func height(cell: Vector2i) -> float:
	return elevation(depth(cell))

func cell_corner(cell: Vector2i) -> Vector3:
	return origin + Vector3(cell.x * CELL_SIZE, 0.0, cell.y * CELL_SIZE)

func exposed(cell: Vector2i, layer: int, normal: Vector3i) -> bool:
	var live_depth := depth(cell)
	if layer < 0 or layer >= live_depth:
		return false
	if normal == Vector3i.UP:
		return layer == live_depth - 1
	if normal in SIDES:
		return depth(cell + Vector2i(normal.x, normal.z)) <= layer
	return false

func can_stand_at(point: Vector2, radius: float) -> bool:
	return can_walk_axis(point, point, radius)

func can_walk_axis(from: Vector2, to: Vector2, radius: float) -> bool:
	if not from.is_finite() or not to.is_finite() or not is_finite(radius) or radius < 0.0:
		return false
	if from.x != to.x and from.y != to.y:
		return false
	var floor_origin := Vector2(origin.x, origin.z)
	var low := from.min(to) - floor_origin
	var high := from.max(to) - floor_origin
	var first := Vector2i(((low - Vector2.ONE * radius) / CELL_SIZE).floor())
	var last := Vector2i(((high + Vector2.ONE * radius) / CELL_SIZE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, z)
			if height(cell) <= WALK_HEIGHT:
				continue
			var corner := Vector2(cell) * CELL_SIZE
			var gap := (corner - high).max(low - corner - Vector2.ONE * CELL_SIZE).max(Vector2.ZERO)
			if gap.length_squared() < radius * radius or gap == Vector2.ZERO:
				return false
	return true

func aim(from: Vector3, direction: Vector3, horizontal_reach: float) -> Hit:
	var hit := Hit.new()
	if live_count == 0 or not from.is_finite() or not direction.is_finite():
		return hit
	if direction.is_zero_approx() or not is_finite(horizontal_reach) or horizontal_reach <= 0.0:
		return hit
	var unit := direction.normalized()
	var point := (from - origin) / GRID_SCALE
	var ray := unit / GRID_SCALE
	var travel := Vector2(unit.x, unit.z).length()
	var reach_limit := horizontal_reach / travel if travel > 0.0 else INF
	var enter := 0.0
	var exit := INF
	var step := Vector3i(ray.sign())
	var incoming := Vector3i.ZERO
	var lower := Vector3(_bounds.position.x, 0.0, _bounds.position.y)
	var upper := Vector3(_bounds.end.x, _height_limit / LAYER_HEIGHT, _bounds.end.y)
	for axis in 3:
		if ray[axis] == 0.0:
			if point[axis] < lower[axis] or point[axis] >= upper[axis]:
				return hit
			continue
		var first := (lower[axis] - point[axis]) / ray[axis]
		var last := (upper[axis] - point[axis]) / ray[axis]
		var near_time := minf(first, last)
		if near_time > enter + RAY_EPSILON:
			incoming = Vector3i.ZERO
		if near_time >= 0.0 and near_time >= enter - RAY_EPSILON:
			incoming[axis] = -step[axis]
		enter = maxf(enter, near_time)
		exit = minf(exit, maxf(first, last))
	if enter >= exit or enter > reach_limit:
		return hit

	var start := point + ray * enter
	var slot := Vector3i(start.floor())
	var crossings := Vector3(INF, INF, INF)
	var deltas := Vector3(INF, INF, INF)
	for axis in 3:
		if step[axis] == 0:
			continue
		var boundary := roundf(start[axis])
		if absf(start[axis] - boundary) <= RAY_EPSILON:
			slot[axis] = int(boundary) - int(step[axis] < 0)
		var next_line := slot[axis] + int(step[axis] > 0)
		crossings[axis] = (next_line - point[axis]) / ray[axis]
		deltas[axis] = absf(1.0 / ray[axis])
	var distance := enter
	for visit in RAY_STEPS:
		if distance >= exit or distance > reach_limit:
			break
		hit.steps = visit + 1
		var cell := Vector2i(slot.x, slot.z)
		var id := id_at(cell, slot.y)
		if id >= 0:
			# Simultaneous crossings only count if the entered slot has a real face there.
			for axis in [1, 0, 2]:
				if incoming[axis] == 0:
					continue
				var normal := Vector3i.ZERO
				normal[axis] = incoming[axis]
				if exposed(cell, slot.y, normal):
					hit.id = id
					hit.cell = cell
					hit.layer = slot.y
					hit.normal = normal
					hit.position = from + unit * distance
					return hit
			return hit
		distance = minf(crossings.x, minf(crossings.y, crossings.z))
		incoming = Vector3i.ZERO
		for axis in 3:
			if absf(crossings[axis] - distance) <= RAY_EPSILON:
				slot[axis] += step[axis]
				crossings[axis] += deltas[axis]
				incoming[axis] = -step[axis]
	return hit
