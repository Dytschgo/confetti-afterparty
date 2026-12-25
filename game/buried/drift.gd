extends "res://game/buried/dense_pilot.gd"
## A live height field. Recipe addresses remain immutable when a scrap slides.
const FOOTPRINT := Vector2(10.0, 7.6)
## Finer horizontal sampling concentrates real scraps on shallow treads.
## Keep the vertical pitch and FLOOR size distribution for both layouts.
const EDGE_PITCH := Vector2(0.05, 0.028)
const CAPACITY := 96
const REACH := 3.8
const SIDES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var changed := {}
var slides := 0
var shifted := {}
var _links: Array[PackedInt32Array] = []
var _moving := {}

func _footprint() -> Vector2:
	return FOOTPRINT

func _profile(cell: int) -> float:
	var p := column_center(cell) - CENTER
	var x := p.x + 0.18 * sin(2.4 * p.y) + 0.10 * sin(3.1 * p.x + p.y)
	var z := p.y + 0.22 * sin(1.7 * p.x) + 0.08 * cos(4.0 * p.y - p.x)
	var a := Vector2((x + 0.84) / 2.88, (z + 0.28) / 2.28)
	var b := Vector2((x - 1.12) / 2.42, (z - 0.24) / 1.88)
	var c := Vector2((x + 1.64) / 1.65, (z - 0.84) / 1.6)
	var h := 2.02 * pow(maxf(0, 1 - a.length_squared()), 2.65)
	var shoulder := 1.61 * pow(maxf(0, 1 - b.length_squared()), 2.5)
	h = maxf(h, shoulder) + 0.34 * minf(h, shoulder)
	h += 0.44 * pow(maxf(0, 1 - c.length_squared()), 2.2)
	var hash_value := PileView._hash(cell ^ seed_value)
	if h >= 0.016:
		return h + minf(0.045, h * 0.44) * (float(hash_value & 255) / 127.5 - 1)
	# Seeded local minima keep the loose fringe separated, without regular rows.
	var distance := minf(a.length(), minf(b.length(), c.length()))
	if distance > 1.44 or (hash_value & 65535) > 4800 * (1.5 - distance):
		return 0
	var fringe_radius := roundi(0.2 / pitch.x)
	for dz in range(-fringe_radius, fringe_radius + 1):
		for dx in range(-fringe_radius, fringe_radius + 1):
			if (PileView._hash((cell + dz * columns.x + dx) ^ seed_value) & 65535) < (hash_value & 65535):
				return 0
	return pitch.y

func setup(seed_input: int, lattice := PITCH_15X) -> bool:
	if lattice not in [PITCH_15X, EDGE_PITCH] or not super.setup(seed_input, lattice):
		return false
	_slots.resize(cell_count() * CAPACITY)
	for cell in cell_count():
		if depth(cell) >= CAPACITY:
			return false
		for layer in depth(cell):
			_slots[cell * CAPACITY + layer] = first_id(cell) + layer
		var links := PackedInt32Array()
		for side: Vector2i in SIDES:
			var other := cell_index(cell_coord(cell) + side)
			if other >= 0:
				links.append(other)
		_links.append(links)
		if depth(cell):
			changed[cell] = true
	_relax()
	changed.clear()
	shifted.clear()
	slides = 0
	return true

func piece(cell: int, layer: int) -> int:
	return _slots[cell * CAPACITY + layer]

func take_top(cell: int) -> int:
	if cell < 0 or cell >= cell_count() or not depth(cell):
		return -1
	_depth[cell] -= 1
	var id := piece(cell, depth(cell))
	_spent[id >> 3] |= 1 << (id & 7)
	_moving.erase(id)
	changed[cell] = true
	live_count -= 1
	return id

func limit_between(a: int, b: int) -> int:
	var edge_hash := PileView._hash(mini(a, b) * 7919 + maxi(a, b) + seed_value)
	# Halve the expected drop per step to retain the average grade in metres.
	if pitch == EDGE_PITCH:
		return 3 if (edge_hash & 3) == 0 else 2
	return 4 + (edge_hash & 1)

# Each hop strictly lowers potential energy. Revisit only edges touching a change.
func _relax() -> void:
	var queue := changed.keys()
	var pending := changed.duplicate()
	var cursor := 0
	while cursor < queue.size():
		var a: int = queue[cursor]
		cursor += 1
		pending.erase(a)
		for b in _links[a]:
			var high := a if depth(a) > depth(b) else b
			var low := b if high == a else a
			var excess := depth(high) - depth(low) - limit_between(a, b)
			if excess <= 0:
				continue
			for hop in ((excess + 1) >> 1):
				_depth[high] -= 1
				var id := piece(high, depth(high))
				_slots[low * CAPACITY + depth(low)] = id
				_moving[id] = low
				shifted[id] = true
				_depth[low] += 1
				slides += 1
			for cell: int in [high, low]:
				changed[cell] = true
				if not pending.has(cell):
					pending[cell] = true
					queue.append(cell)

func aim(eye: Vector3, direction: Vector3) -> Vector3:
	var step := direction.normalized() * (REACH / 304.0)
	var point := eye
	for i in 305:
		if point.y < 0:
			break
		if height_at(Vector2(point.x, point.z)) > point.y:
			return point
		point += step
	return Vector3.INF

func pull(eye: Vector3, direction: Vector3) -> PackedInt32Array:
	changed.clear()
	shifted.clear()
	var ids := PackedInt32Array()
	var hit := aim(eye, direction)
	if hit == Vector3.INF:
		return ids
	var center := Vector2(hit.x, hit.z)
	var at := Vector2i(((center - Vector2(origin.x, origin.z)) / pitch.x).floor())
	var radius := ceili(0.57 / pitch.x)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cell := cell_index(at + Vector2i(dx, dz))
			if cell < 0 or not depth(cell):
				continue
			var d := column_center(cell).distance_to(center)
			if d > 0.57 or absf(depth(cell) * pitch.y - hit.y) > 0.74:
				continue
			for layer in mini(depth(cell), ceili(3.0 * (1.0 - d / 0.58))):
				ids.append(take_top(cell))
	_relax()
	return ids

func records(low_graphics := false) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(live_count * PileView.STRIDE)
	var at := 0
	for cell in cell_count():
		for layer in depth(cell):
			write_piece(cell, layer, low_graphics, data, at)
			at += PileView.STRIDE
	return data

func write_piece(cell: int, layer: int, low: bool, data: PackedFloat32Array, at: int) -> void:
	_pose(piece(cell, layer), cell, layer, layer, depth(cell), low, data, at)
	if layer == 0:
		# Ground contact for loose paper. Keep the approved size and spin.
		var axis := Vector3(data[at], data[at+4], data[at+8])
		var flat := Basis(Vector3.UP, -atan2(axis.z, axis.x)).scaled(Vector3.ONE * axis.length())
		for row in 3:
			for col in 3:
				data[at + row*4 + col] = flat[col][row]
		data[at+14] = absf(data[at+14]) * 0.25
		data[at+7] = 0.004 + data[at+7] * 0.25

# The mask records ownership. A sparse ordered list preserves history-dependent slides.
func placements() -> PackedInt32Array:
	var pairs := PackedInt32Array()
	for cell in cell_count():
		for layer in depth(cell):
			var id := piece(cell, layer)
			if _moving.has(id):
				pairs.append(id)
				pairs.append(cell)
	return pairs

func restore(mask: PackedByteArray, pairs := PackedInt32Array()) -> bool:
	if mask.size() != _spent.size() or live_count != initial_count or pairs.size() % 2:
		return false
	if initial_count % 8 and mask[-1] >> (initial_count % 8):
		return false
	var moved := {}
	var counts := PackedByteArray()
	counts.resize(cell_count())
	for i in range(0, pairs.size(), 2):
		var id := pairs[i]
		var cell := pairs[i+1]
		if id < 0 or id >= initial_count or cell < 0 or cell >= cell_count() or moved.has(id) or mask[id >> 3] & (1 << (id & 7)):
			return false
		moved[id] = cell
		if counts[cell] >= CAPACITY:
			return false
		counts[cell] += 1
	var slots := PackedInt32Array()
	slots.resize(_slots.size())
	var depths := PackedByteArray()
	depths.resize(cell_count())
	var total := 0
	for cell in cell_count():
		for id in range(first_id(cell), first_id(cell) + initial_depth(cell)):
			if moved.has(id) or mask[id >> 3] & (1 << (id & 7)):
				continue
			if depths[cell] + counts[cell] >= CAPACITY:
				return false
			slots[cell * CAPACITY + depths[cell]] = id
			depths[cell] += 1
			total += 1
	for id: int in moved:
		var cell: int = moved[id]
		slots[cell * CAPACITY + depths[cell]] = id
		depths[cell] += 1
	if not pairs.is_empty():
		for cell in cell_count():
			for other in _links[cell]:
				if depths[cell] - depths[other] > limit_between(cell, other):
					return false
	_slots = slots
	_depth = depths
	_spent = mask.duplicate()
	_moving = moved
	live_count = total + moved.size()
	if pairs.is_empty():
		for cell in cell_count():
			if depth(cell):
				changed[cell] = true
		_relax()
		changed.clear()
	return true
