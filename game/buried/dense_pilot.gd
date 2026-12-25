extends RefCounted
## Experimental dense paper pilot: one compact standing-height bank of floor-scale paper.
##
## Opt-in and offline only. Nothing in the game, its saves or its defaults loads this file. It tests
## how fine a lattice the approved FLOOR silhouettes and sizes need before a carved face looks solid.
## The packed pile uses one piece per 0.25 × 0.25 × 0.07 m slot. Here the lattice pitch is a
## parameter, and every slot still holds exactly one individually addressed scrap:
## (column x, column z, recipe layer) → ID, assigned column by column from the floor up.
## There is no filler, duplicate or decorative copy. The only persistent state is one spent bit per ID.
## Collision is the live column heights (depth × vertical pitch), the same lattice the drawn pieces
## sit in, so a cut that removes IDs clears exactly the space their poses occupied.

const PileView = preload("res://game/buried/packed_pile_view.gd")

const VERSION := 1
## Pitches in meters. BASELINE is the packed pile's current slot. The first two dense candidates
## bracket about 10 times its slot density: 8 × and 12.5 ×. PITCH_15X keeps the 0.10 m column and
## tightens the vertical step to 28 mm (15.625 ×) to close the treads left on cut walls at 12.5 ×.
const BASELINE := Vector2(0.25, 0.07)
const PITCH_8X := Vector2(0.125, 0.035)
const PITCH_12X := Vector2(0.10, 0.035)
const PITCH_15X := Vector2(0.10, 0.028)
## Bank footprint and crest. The block sits on open dance floor in front of the entry.
const CENTER := Vector2(0.0, 2.0)
const SIZE := Vector2(2.5, 1.0)
const CREST := 1.75
const WALK_HEIGHT := 0.30
## The cut through the full depth of the bank, at most 0.8 m wide. Columns whose centers lie inside
## are emptied, so the coarse baseline grid opens 1.0 m, 8 × 0.75 m and 12.5 × 0.8 m.
const CUT := Rect2(Vector2(-0.4, 1.4), Vector2(0.8, 1.2))
const JITTER := 0.7
const TILT := Vector2(0.06, 0.85)

var seed_value := 0
var pitch := BASELINE
var columns := Vector2i.ZERO
var initial_count := 0
var live_count := 0
var origin := Vector3.ZERO
var _initial := PackedByteArray()
var _depth := PackedByteArray()
var _offset := PackedInt32Array()
var _slots := PackedInt32Array()
var _spent := PackedByteArray()

func _footprint() -> Vector2:
	return SIZE

func setup(seed_input: int, lattice: Vector2) -> bool:
	if not _initial.is_empty() or lattice.x <= 0.0 or lattice.y <= 0.0:
		return false
	var size := _footprint()
	var counts := size / lattice.x
	columns = Vector2i(roundi(counts.x), roundi(counts.y))
	if not is_equal_approx(columns.x * lattice.x, size.x) or not is_equal_approx(columns.y * lattice.x, size.y):
		return false
	seed_value = seed_input
	pitch = lattice
	origin = Vector3(CENTER.x - size.x * 0.5, 0.0, CENTER.y - size.y * 0.5)
	var cells := columns.x * columns.y
	_initial.resize(cells)
	_offset.resize(cells + 1)
	var total := 0
	for cell in cells:
		var layers := clampi(roundi(_profile(cell) / pitch.y), 0, 255)
		_initial[cell] = layers
		_offset[cell] = total
		total += layers
	_offset[cells] = total
	_depth = _initial.duplicate()
	initial_count = total
	live_count = total
	_slots.resize(total)
	for id in total:
		_slots[id] = id
	_spent.resize((total + 7) >> 3)
	_spent.fill(0)
	return true

## Bank height in meters at a column center: a flat crest with slumped front and back shoulders,
## tapered ends and a small per-column wobble so the top breaks up instead of terracing.
func _profile(cell: int) -> float:
	var center := column_center(cell)
	var local := center - CENTER
	var across := absf(local.y) / (SIZE.y * 0.5)
	var shoulder := 1.0 if across <= 0.5 else lerpf(1.0, 0.62, (across - 0.5) / 0.5)
	var along := (SIZE.x * 0.5 - absf(local.x)) / 0.55
	var taper := lerpf(0.35, 1.0, smoothstep(0.0, 1.0, along))
	var wave := 0.04 * sin(center.x * 3.1 + 0.7) + 0.03 * sin(center.x * 7.3 + center.y * 5.0)
	var h := PileView._hash(_cell_key(cell) ^ (seed_value * 0x45d9f3b))
	var wobble := (float(h & 1023) / 1023.0 - 0.5) * 0.05
	return maxf(0.0, CREST * shoulder * taper + wave + wobble)

## Rounded to 1 mm so the same column center gives the same wobble at every pitch.
func _cell_key(cell: int) -> int:
	var center := column_center(cell)
	return (roundi(center.x * 1000.0) & 0xffff) | ((roundi(center.y * 1000.0) & 0xffff) << 16)

func cell_count() -> int:
	return _initial.size()

func cell_index(coord: Vector2i) -> int:
	if coord.x < 0 or coord.y < 0 or coord.x >= columns.x or coord.y >= columns.y:
		return -1
	return coord.y * columns.x + coord.x

func cell_coord(cell: int) -> Vector2i:
	return Vector2i(cell % columns.x, cell / columns.x)

func column_center(cell: int) -> Vector2:
	var coord := cell_coord(cell)
	return Vector2(origin.x, origin.z) + (Vector2(coord) + Vector2.ONE * 0.5) * pitch.x

func depth(cell: int) -> int:
	return _depth[cell]

func initial_depth(cell: int) -> int:
	return _initial[cell]

func live_depths() -> PackedByteArray:
	return _depth

func first_id(cell: int) -> int:
	return _offset[cell]

## The stable recipe address of an ID: column x, column z and the layer it was built at.
func address(id: int) -> Vector3i:
	if id < 0 or id >= initial_count:
		return Vector3i(-1, -1, -1)
	var low := 0
	var high := _initial.size() - 1
	while low < high:
		var middle := (low + high + 1) >> 1
		if _offset[middle] <= id:
			low = middle
		else:
			high = middle - 1
	var coord := cell_coord(low)
	return Vector3i(coord.x, coord.y, id - _offset[low])

func id_at_address(at: Vector3i) -> int:
	var cell := cell_index(Vector2i(at.x, at.y))
	if cell < 0 or at.z < 0 or at.z >= _initial[cell]:
		return -1
	return _offset[cell] + at.z

func is_live(id: int) -> bool:
	return id >= 0 and id < initial_count and (_spent[id >> 3] & (1 << (id & 7))) == 0

## Removes the top live piece of a column, as a vacuum peel from above would. Returns its ID or -1.
func take_top(cell: int) -> int:
	if cell < 0 or cell >= _depth.size() or _depth[cell] == 0:
		return -1
	var top := _depth[cell] - 1
	var id := _slots[_offset[cell] + top]
	_depth[cell] = top
	_spent[id >> 3] |= 1 << (id & 7)
	live_count -= 1
	return id

## Peels every column whose center lies in `rect` down to the floor. Returns the removed IDs in order.
func cut(rect: Rect2) -> PackedInt32Array:
	var removed := PackedInt32Array()
	for cell in _depth.size():
		if not rect.has_point(column_center(cell)):
			continue
		while _depth[cell] > 0:
			removed.append(take_top(cell))
	return removed

func spent_mask() -> PackedByteArray:
	return _spent.duplicate()

## Rebuilds the live columns from a spent mask on a freshly built recipe with the same seed and pitch.
func restore(mask: PackedByteArray) -> bool:
	if mask.size() != _spent.size() or live_count != initial_count:
		return false
	_spent = mask.duplicate()
	live_count = 0
	for cell in _initial.size():
		var live := 0
		for layer in _initial[cell]:
			var id := _offset[cell] + layer
			if is_live(id):
				_slots[_offset[cell] + live] = id
				live += 1
		_depth[cell] = live
		live_count += live
	return true

func height_at(point: Vector2) -> float:
	var coord := Vector2i(((point - Vector2(origin.x, origin.z)) / pitch.x).floor())
	var cell := cell_index(coord)
	return _depth[cell] * pitch.y if cell >= 0 else 0.0

## Same rule as PackedPile.can_walk_axis over this pilot's columns: a disc of `radius` swept along
## one axis may not overlap a column taller than WALK_HEIGHT.
func can_walk_axis(from: Vector2, to: Vector2, radius: float) -> bool:
	if from.x != to.x and from.y != to.y:
		return false
	var base := Vector2(origin.x, origin.z)
	var low := from.min(to) - base
	var high := from.max(to) - base
	var first := Vector2i(((low - Vector2.ONE * radius) / pitch.x).floor())
	var last := Vector2i(((high + Vector2.ONE * radius) / pitch.x).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := cell_index(Vector2i(x, z))
			if cell < 0 or _depth[cell] * pitch.y <= WALK_HEIGHT:
				continue
			var corner := Vector2(x, z) * pitch.x
			var gap := (corner - high).max(low - corner - Vector2.ONE * pitch.x).max(Vector2.ZERO)
			if gap.length_squared() < radius * radius or gap == Vector2.ZERO:
				return false
	return true

## Logical records of every live piece, in the packed pile's audit format: transform rows, then
## full ID, shape * 8 + palette, fold and the layers of paper above it. Settled layers drop each
## piece by the spent layers beneath it.
func records(low_graphics := false) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(live_count * PileView.STRIDE)
	var at := 0
	for cell in _depth.size():
		var live := _depth[cell]
		for layer in live:
			var id := _slots[_offset[cell] + layer]
			_pose(id, cell, id - _offset[cell], layer, live, low_graphics, data, at)
			at += PileView.STRIDE
	return data

## One piece's pose from its ID alone, with the packed pile's hash, shape, size, tilt, palette and
## fold draws. Only the lattice it is placed on is scaled to the pitch.
func _pose(id: int, cell: int, recipe_layer: int, layer: int, live: int, low_graphics: bool,
		data: PackedFloat32Array, at: int) -> void:
	var h := PileView._hash(id ^ (seed_value * 0x45d9f3b) ^ (VERSION << 28))
	var g := PileView._hash(h)
	var u := float(h & 0xffff) / 65535.0
	var v := float((h >> 16) & 0xffff) / 65535.0
	var w := float(g & 0xffff) / 65535.0
	var t := float((g >> 16) & 0xffff) / 65535.0
	var shape := (h >> 24) % PileView.SHAPE_COUNT
	var radius := PileView.matched_half_size(shape, w, PileView.PaperScale.FLOOR, low_graphics)
	var axis := Vector3(cos(v * TAU), 0.0, sin(v * TAU))
	var tilt := lerpf(TILT.x, TILT.y, pow(t, 1.8))
	var basis := (Basis(axis, tilt) * Basis(Vector3.UP, u * TAU)).scaled(Vector3.ONE * radius)
	var coord := cell_coord(cell)
	var settle := (recipe_layer - layer) * pitch.y
	var position := origin + Vector3(
		pitch.x * (coord.x + 0.5 + (float((g >> 3) & 255) / 255.0 - 0.5) * JITTER),
		(recipe_layer + 0.5) * pitch.y + (float((h >> 5) & 63) / 63.0 - 0.5) * 0.02 * pitch.y / BASELINE.y - settle,
		pitch.x * (coord.y + 0.5 + (float((g >> 11) & 255) / 255.0 - 0.5) * JITTER))
	var color := ((g >> 20) ^ (id * 73)) % PileView.PALETTE_COUNT
	var fold := (float((g >> 26) & 31) / 31.0) * 0.55 * (1.0 if (h & 0x40000) == 0 else -1.0)
	var values := [basis.x.x, basis.y.x, basis.z.x, position.x, basis.x.y, basis.y.y, basis.z.y, position.y,
		basis.x.z, basis.y.z, basis.z.z, position.z, id, shape * 8 + color, fold, live - 1 - layer]
	for index in PileView.STRIDE:
		data[at + index] = values[index]

func memory_report() -> Dictionary:
	return {"pieces": initial_count, "columns": _initial.size(), "persistent_spent_bytes": _spent.size(),
		"slots_bytes": _slots.size() * 4, "columns_bytes": _initial.size() * 2 + _offset.size() * 4,
		"gpu_record_bytes": initial_count * PileView.STRIDE * 4}
