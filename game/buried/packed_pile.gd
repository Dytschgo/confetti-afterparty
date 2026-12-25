extends RefCounted
## One-to-one packed paper pile for the 25 × 22 m dance floor.
##
## Every occupied lattice slot holds exactly one paper piece with a stable pile ID. IDs are
## assigned once from the recipe, column by column from the floor up. The opt-in chokepoint
## can remap these same IDs to settled slots. The only persistent per-piece state is one spent bit.
## Removing a piece lets the pieces above it settle one layer, so every live piece stays
## supported. The view draws pieces straight from these arrays. Nothing here allocates a node,
## body or script per piece.

signal pieces_taken(ids: PackedInt32Array, cells: PackedInt32Array)

const RECIPE_VERSION := 1
const CAMPAIGN_RECIPE_VERSION := 2
const COVERAGE_EXPERIMENT_VERSION := 3
const COVERAGE_EXPERIMENT_COUNT := 100_000
const CELL_SIZE := 0.25
const LAYER_HEIGHT := 0.07
const MAX_LAYERS := 37
const MAX_HEIGHT := MAX_LAYERS * LAYER_HEIGHT
# Same 100 × 88 quarter-meter grid as verify/buried_floor_mask.json.
const ROOM_ORIGIN := Vector3(-12.5, 0.0, -11.0)
const GRID := Vector2i(100, 88)
const GRID_SCALE := Vector3(CELL_SIZE, LAYER_HEIGHT, CELL_SIZE)
# The pile stays off the stage apron, the booth row, the fan and remote, and the entry corridor
# from the return gate to the cleanup station.
const FOOTPRINT := Rect2(Vector2(-12.0, -8.75), Vector2(20.75, 14.25))
const RESERVED: Array[Rect2] = [Rect2(Vector2(4.9, -8.75), Vector2(3.85, 4.35))]
const CAMPAIGN_RESERVED: Array[Rect2] = [
	Rect2(-1.5, -8.25, 3.0, 13.75), # Fan landing lane and access from the return door.
	Rect2(-7.25, -3.75, 6.0, 2.5), # Disco Skate and approach from the runway.
	Rect2(1.25, -6.75, 4.0, 2.0), # Runway to the remote and fan apron.
]
const COVERAGE_RESERVED: Array[Rect2] = [
	Rect2(Vector2(-9.75, 4.0), Vector2(11.0, 1.5)), # Authored station turn and front apron.
	Rect2(Vector2(-1.25, -8.5), Vector2(8.5, 2.0)), # Authored lane-to-switch turn.
]
const ENTRY := Vector2(0.0, 7.9)
const STATION_APRON := Vector2(-7.05, 6.4)
const SERVICE_WAYPOINTS: Array[Vector2] = [ENTRY, Vector2(-3.25, 6.35), STATION_APRON, Vector2(4.0, 6.6)]
const WALK_HEIGHT := 0.30
const RAY_STEPS := 160
const RAY_EPSILON := 0.00001
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

class Hit:
	var id := -1
	var cell := -1
	var layer := -1
	var normal := Vector3i.ZERO
	var position := Vector3.ZERO
	var steps := 0

var seed_value := 0
var recipe_version := RECIPE_VERSION
var target_count := 0
var initial_count := 0
var live_count := 0
# Per column (GRID.x * GRID.y): initial and live depth, and the first pile ID in the column.
var _initial := PackedByteArray()
var _depth := PackedByteArray()
var _offset := PackedInt32Array()
# Per piece: the ID that occupies each slot of its column, packed bottom-up. Entries past the
# live depth are stale.
var _slots := PackedInt32Array()
# The authoritative state: one spent bit per pile ID.
var _spent := PackedByteArray()
var _taking := false

## Builds the recipe for exactly `count` pieces. The same seed and count rebuild identical IDs.
func setup(seed_input: int, count: int, version := RECIPE_VERSION) -> bool:
	if version not in [RECIPE_VERSION, CAMPAIGN_RECIPE_VERSION, COVERAGE_EXPERIMENT_VERSION] \
			or count <= 0 or count > GRID.x * GRID.y * MAX_LAYERS or not _initial.is_empty():
		return false
	if version == COVERAGE_EXPERIMENT_VERSION and count != COVERAGE_EXPERIMENT_COUNT:
		return false
	recipe_version = version
	seed_value = seed_input
	target_count = count
	var depths := _recipe_depths(seed_input, count)
	if depths.is_empty():
		return false
	return _initialize_columns(depths)

func _initialize_columns(depths: PackedByteArray) -> bool:
	_initial = depths
	_depth = depths.duplicate()
	_offset.resize(depths.size() + 1)
	var total := 0
	for index in depths.size():
		_offset[index] = total
		total += depths[index]
	_offset[depths.size()] = total
	if total != target_count:
		return false
	initial_count = total
	live_count = total
	_slots.resize(total)
	for id in total:
		_slots[id] = id
	_spent.resize((total + 7) >> 3)
	_spent.fill(0)
	return true

## Empty for recipes whose stable IDs are their initial slot indices.
func recipe_slots() -> PackedInt32Array:
	return PackedInt32Array()

func recipe_layer(id: int, cell: int) -> int:
	return id - first_id(cell)

## Restores a spent mask from `spent_mask()` onto a freshly built recipe.
func restore(mask: PackedByteArray) -> bool:
	if mask.size() != _spent.size() or live_count != initial_count:
		return false
	_spent = mask.duplicate()
	live_count = 0
	var recipe_ids := recipe_slots()
	for cell in _initial.size():
		var base := _offset[cell]
		var live := 0
		for layer in _initial[cell]:
			var slot := base + layer
			var id := recipe_ids[slot] if not recipe_ids.is_empty() else slot
			if not _is_spent(id):
				_slots[base + live] = id
				live += 1
		_depth[cell] = live
		live_count += live
	return true

func spent_mask() -> PackedByteArray:
	return _spent.duplicate()

func cell_count() -> int:
	return _initial.size()

func cell_index(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID.x or cell.y >= GRID.y:
		return -1
	return cell.y * GRID.x + cell.x

func cell_coord(index: int) -> Vector2i:
	return Vector2i(index % GRID.x, index / GRID.x)

func depth(cell: int) -> int:
	return _depth[cell] if cell >= 0 else 0

func depth_at(cell: Vector2i) -> int:
	var index := cell_index(cell)
	return _depth[index] if index >= 0 else 0

func initial_depth(cell: int) -> int:
	return _initial[cell] if cell >= 0 else 0

func first_id(cell: int) -> int:
	return _offset[cell]

func live_depths() -> PackedByteArray:
	return _depth

func initial_depths() -> PackedByteArray:
	return _initial

func offsets() -> PackedInt32Array:
	return _offset

func slots() -> PackedInt32Array:
	return _slots

func is_live(id: int) -> bool:
	return id >= 0 and id < initial_count and not _is_spent(id)

func _is_spent(id: int) -> bool:
	return (_spent[id >> 3] & (1 << (id & 7))) != 0

## The column that owns an ID in the recipe.
func cell_of(id: int) -> int:
	if id < 0 or id >= initial_count:
		return -1
	var low := 0
	var high := _initial.size() - 1
	while low < high:
		var middle := (low + high + 1) >> 1
		if _offset[middle] <= id:
			low = middle
		else:
			high = middle - 1
	return low

## The current settled layer of a live ID, or -1.
func layer_of(id: int) -> int:
	if not is_live(id):
		return -1
	var cell := cell_of(id)
	var base := _offset[cell]
	# Pieces below this one may have been taken, so search downward from its initial layer.
	for layer in range(mini(recipe_layer(id, cell), _depth[cell] - 1), -1, -1):
		if _slots[base + layer] == id:
			return layer
	return -1

func id_at(cell: int, layer: int) -> int:
	if cell < 0 or layer < 0 or layer >= _depth[cell]:
		return -1
	return _slots[_offset[cell] + layer]

func cell_corner(cell: int) -> Vector3:
	var coord := cell_coord(cell)
	return ROOM_ORIGIN + Vector3(coord.x * CELL_SIZE, 0.0, coord.y * CELL_SIZE)

func height(cell: int) -> float:
	return depth(cell) * LAYER_HEIGHT

func height_at(point: Vector2) -> float:
	return depth_at(_cell_for_point(point)) * LAYER_HEIGHT

func _cell_for_point(point: Vector2) -> Vector2i:
	return Vector2i(floori((point.x - ROOM_ORIGIN.x) / CELL_SIZE), floori((point.y - ROOM_ORIGIN.z) / CELL_SIZE))

func exposed(cell: int, layer: int, normal: Vector3i) -> bool:
	if cell < 0 or layer < 0 or layer >= _depth[cell]:
		return false
	if normal == Vector3i.UP:
		return layer == _depth[cell] - 1
	if normal.y != 0 or absi(normal.x) + absi(normal.z) != 1:
		return false
	var coord := cell_coord(cell) + Vector2i(normal.x, normal.z)
	return depth_at(coord) <= layer

## True when a live slot has open air on its top or one of its four sides.
func open_slot(cell: int, layer: int) -> bool:
	if cell < 0 or layer < 0 or layer >= _depth[cell]:
		return false
	if layer == _depth[cell] - 1:
		return true
	var coord := cell_coord(cell)
	for side in SIDES:
		if depth_at(coord + side) <= layer:
			return true
	return false

## Grid traversal over the live slots. A hit is the first occupied slot entered through an open
## face. The step count bounds the cost of an aim query.
func aim(from: Vector3, direction: Vector3, reach: float) -> Hit:
	var hit := Hit.new()
	if live_count == 0 or not from.is_finite() or not direction.is_finite() or direction.is_zero_approx():
		return hit
	if not is_finite(reach) or reach <= 0.0:
		return hit
	var unit := direction.normalized()
	var point := (from - ROOM_ORIGIN) / GRID_SCALE
	var ray := unit / GRID_SCALE
	var enter := 0.0
	var exit := reach
	var step := Vector3i(ray.sign())
	var incoming := Vector3i.ZERO
	var lower := Vector3.ZERO
	var upper := Vector3(GRID.x, MAX_LAYERS, GRID.y)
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
	if enter >= exit:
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
		if distance >= exit:
			break
		hit.steps = visit + 1
		var cell := cell_index(Vector2i(slot.x, slot.z))
		var id := id_at(cell, slot.y)
		if id >= 0:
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

## Unique live IDs that the hits still address, in hit order.
func exposed_ids(hits: Array, limit: int) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for hit: Hit in hits:
		if ids.size() >= limit:
			break
		if hit == null or not is_live(hit.id) or ids.has(hit.id):
			continue
		if id_at(hit.cell, hit.layer) == hit.id and exposed(hit.cell, hit.layer, hit.normal):
			ids.append(hit.id)
	return ids

## Removes validated IDs. `commit` receives the offered IDs and returns those its ledger accepted.
## Without a commit callback, the pile's own mask is authoritative.
func take_hits(hits: Array, limit: int, commit := Callable()) -> PackedInt32Array:
	if _taking:
		return PackedInt32Array()
	var offered := exposed_ids(hits, limit)
	if offered.is_empty():
		return offered
	_taking = true
	var accepted: PackedInt32Array = commit.call(offered) if commit.is_valid() else offered
	var removed := PackedInt32Array()
	var cells := PackedInt32Array()
	for id in accepted:
		if not offered.has(id) or not is_live(id):
			continue
		var cell := cell_of(id)
		var layer := layer_of(id)
		var base := _offset[cell]
		var top := _depth[cell] - 1
		for index in range(layer, top):
			_slots[base + index] = _slots[base + index + 1]
		_depth[cell] = top
		_spent[id >> 3] |= 1 << (id & 7)
		removed.append(id)
		cells.append(cell)
	live_count -= removed.size()
	_taking = false
	if not removed.is_empty():
		pieces_taken.emit(removed, cells)
	return removed

func can_stand_at(point: Vector2, radius: float) -> bool:
	return can_walk_axis(point, point, radius)

func can_walk_axis(from: Vector2, to: Vector2, radius: float) -> bool:
	if not from.is_finite() or not to.is_finite() or not is_finite(radius) or radius < 0.0:
		return false
	if from.x != to.x and from.y != to.y:
		return false
	var floor_origin := Vector2(ROOM_ORIGIN.x, ROOM_ORIGIN.z)
	var low := from.min(to) - floor_origin
	var high := from.max(to) - floor_origin
	var first := Vector2i(((low - Vector2.ONE * radius) / CELL_SIZE).floor())
	var last := Vector2i(((high + Vector2.ONE * radius) / CELL_SIZE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if depth_at(Vector2i(x, z)) * LAYER_HEIGHT <= WALK_HEIGHT:
				continue
			var corner := Vector2(x, z) * CELL_SIZE
			var gap := (corner - high).max(low - corner - Vector2.ONE * CELL_SIZE).max(Vector2.ZERO)
			if gap.length_squared() < radius * radius or gap == Vector2.ZERO:
				return false
	return true

func safe_position(point: Vector2, radius: float) -> Vector2:
	if can_stand_at(point, radius):
		return point
	var nearest := Vector2.INF
	var distance := INF
	for waypoint in SERVICE_WAYPOINTS:
		var gap := point.distance_squared_to(waypoint)
		if gap < distance and can_stand_at(waypoint, radius):
			distance = gap
			nearest = waypoint
	return nearest

## Bytes of state this model keeps per piece, split into persistent and rebuildable parts.
func memory_report() -> Dictionary:
	return {"persistent_spent_bytes": _spent.size(), "slots_bytes": _slots.size() * 4,
		"columns_bytes": _initial.size() * 2 + _offset.size() * 4, "pieces": initial_count}

static func in_footprint(point: Vector2, version := RECIPE_VERSION) -> bool:
	if not FOOTPRINT.has_point(point):
		return false
	for reserved in RESERVED:
		if reserved.has_point(point):
			return false
	if version in [CAMPAIGN_RECIPE_VERSION, COVERAGE_EXPERIMENT_VERSION]:
		for reserved in CAMPAIGN_RESERVED:
			if reserved.has_point(point):
				return false
	if version == COVERAGE_EXPERIMENT_VERSION:
		for reserved in COVERAGE_RESERVED:
			if reserved.has_point(point):
				return false
	return true

## The dune field. Mounds of varied size and orientation, a tall front face toward the entry and a
## settling slope wherever the pile meets a reserved edge. A fill level is solved so the recipe
## holds exactly `count` pieces.
func _recipe_depths(seed_input: int, count: int) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([RECIPE_VERSION, seed_input])
	var mounds: Array[Vector4] = []
	var shapes: Array[Vector3] = []
	for index in 15:
		var center := Vector2(rng.randf_range(FOOTPRINT.position.x + 0.5, FOOTPRINT.end.x - 0.5),
			rng.randf_range(FOOTPRINT.position.y + 0.5, FOOTPRINT.end.y - 1.0))
		var radius := Vector2(rng.randf_range(1.6, 3.6), rng.randf_range(1.3, 2.8))
		mounds.append(Vector4(center.x, center.y, radius.x, radius.y))
		shapes.append(Vector3(rng.randf_range(0.0, PI), rng.randf_range(0.55, 1.25), 0.0))
	var phase := Vector4(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
	var cells := GRID.x * GRID.y
	var raw := PackedFloat32Array()
	raw.resize(cells)
	var edge := _edge_distance()
	# The 100k stress fixture needs steeper slopes beside the reserved service paths.
	var slope_scale := 2.1 if recipe_version == CAMPAIGN_RECIPE_VERSION and count >= 100000 else 1.0
	var relief_scale := 1.0
	if recipe_version == COVERAGE_EXPERIMENT_VERSION:
		# Spend more of the same ID budget above eye height by shortening the shoulders
		# beside clear paths and reducing the difference between dune peaks and troughs.
		slope_scale = 3.5
		relief_scale = 0.55
	# Vary the settling slope so pile edges break into spurs and bays instead of terraces.
	for index in cells:
		if edge[index] > 0.0:
			var coord := cell_coord(index)
			var wobble := 0.55 * sin(coord.x * 0.37 + phase.y) + 0.45 * sin(coord.y * 0.53 + coord.x * 0.21 + phase.z)
			edge[index] = maxf(0.05, edge[index] * (1.0 + 0.32 * wobble) + 0.35 * wobble) * slope_scale
	for index in cells:
		var coord := cell_coord(index)
		var point := Vector2(ROOM_ORIGIN.x, ROOM_ORIGIN.z) + (Vector2(coord) + Vector2.ONE * 0.5) * CELL_SIZE
		if edge[index] < 0.0:
			raw[index] = -INF
			continue
		var value := 0.55
		for mound_index in mounds.size():
			var mound := mounds[mound_index]
			var local := (point - Vector2(mound.x, mound.y)).rotated(-shapes[mound_index].x)
			value += shapes[mound_index].y * exp(-(local / Vector2(mound.z, mound.w)).length_squared())
		# A broken ridge faces the doorway so the first view is a wall of paper.
		var notch := 0.5 + 0.5 * sin(point.x * 0.55 + phase.x) * cos(point.x * 0.23 + phase.w)
		var front := exp(-pow((point.y - 3.9) / 1.5, 2.0)) * lerpf(0.35, 1.45, notch * notch)
		value += front
		value += 0.10 * sin(point.x * 2.3 + phase.y) * sin(point.y * 1.9 + phase.z)
		value += 0.05 * sin(point.x * 5.1 + point.y * 3.7 + phase.w)
		raw[index] = value * relief_scale
	var low := -6.0
	var high := 6.0
	for iteration in 48:
		var level := (low + high) * 0.5
		if _fill_total(raw, edge, level) > count:
			low = level
		else:
			high = level
	var depths := _fill(raw, edge, high)
	var total := 0
	for value in depths:
		total += value
	# Settle the last few pieces deterministically on the columns nearest the next layer change.
	var order := range(cells)
	var gaps := PackedFloat32Array()
	gaps.resize(cells)
	for index in cells:
		gaps[index] = INF if raw[index] == -INF else _layers_exact(raw[index], edge[index], high) - depths[index]
	order.sort_custom(func(a: int, b: int) -> bool: return gaps[a] > gaps[b] if gaps[a] != gaps[b] else a < b)
	var cursor := 0
	while total < count and cursor < order.size():
		var index: int = order[cursor]
		cursor += 1
		if raw[index] != -INF and depths[index] < MAX_LAYERS:
			depths[index] += 1
			total += 1
	if total != count:
		return PackedByteArray()
	return depths

func _layers_exact(value: float, edge_m: float, level: float) -> float:
	# The slope cap keeps pile edges near the angle of repose where they meet open floor.
	var cap := 0.25 + edge_m * 1.45
	# A soft crest rounds the dune tops under the height limit instead of leaving flat mesas.
	var crest := MAX_HEIGHT + LAYER_HEIGHT * 0.5
	var height := minf(crest * tanh(maxf(value - level, 0.0) * 1.7 / crest), cap)
	return clampf(height / LAYER_HEIGHT, 0.0, MAX_LAYERS)

func _fill(raw: PackedFloat32Array, edge: PackedFloat32Array, level: float) -> PackedByteArray:
	var depths := PackedByteArray()
	depths.resize(raw.size())
	for index in raw.size():
		depths[index] = 0 if raw[index] == -INF else int(_layers_exact(raw[index], edge[index], level))
	return depths

func _fill_total(raw: PackedFloat32Array, edge: PackedFloat32Array, level: float) -> int:
	var total := 0
	for index in raw.size():
		if raw[index] != -INF:
			total += int(_layers_exact(raw[index], edge[index], level))
	return total

## Distance in meters from each footprint cell to the nearest open-floor or reserved cell. The
## half-meter margin along the room walls is not an edge, so paper banks against the walls.
## Cells outside the footprint are -1.
func _edge_distance() -> PackedFloat32Array:
	var cells := GRID.x * GRID.y
	var result := PackedFloat32Array()
	result.resize(cells)
	var inner := Rect2(Vector2(ROOM_ORIGIN.x, ROOM_ORIGIN.z) + Vector2.ONE * 0.5, Vector2(GRID) * CELL_SIZE - Vector2.ONE)
	var inside := PackedByteArray()
	inside.resize(cells)
	for index in cells:
		var coord := cell_coord(index)
		var point := Vector2(ROOM_ORIGIN.x, ROOM_ORIGIN.z) + (Vector2(coord) + Vector2.ONE * 0.5) * CELL_SIZE
		inside[index] = 1 if in_footprint(point, recipe_version) else 0
		# Open floor is a zero-distance source. The wall margin never becomes a source.
		result[index] = 1e6 if inside[index] or not inner.has_point(point) else 0.0
	var diagonal := CELL_SIZE * sqrt(2.0)
	var forward := [Vector3i(-1, 0, 0), Vector3i(0, -1, 0), Vector3i(-1, -1, 1), Vector3i(1, -1, 1)]
	var backward := [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 1), Vector3i(-1, 1, 1)]
	for sweep in 2:
		var offsets: Array = forward if sweep == 0 else backward
		for step_index in cells:
			var index := step_index if sweep == 0 else cells - 1 - step_index
			if result[index] == 0.0:
				continue
			var coord := cell_coord(index)
			for offset: Vector3i in offsets:
				var neighbor := cell_index(coord + Vector2i(offset.x, offset.y))
				if neighbor >= 0:
					result[index] = minf(result[index], result[neighbor] + (diagonal if offset.z == 1 else CELL_SIZE))
	for index in cells:
		if not inside[index]:
			result[index] = -1.0
	return result
