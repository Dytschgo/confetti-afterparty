extends RefCounted

const CELL := 1.6
const LOBBY := 520
const DANCE := 1380
const PILE := 240
const STRESS_WIDTH := 76.0
const STRESS_DEPTH := 68.0
const RELIC := Vector2(-5.7, -2.5)
const REMOTE := Vector2(6.5, -5.5)
const FAN_PILE := Vector2(6.8, -8.3)

var points := PackedVector2Array()
var alive := PackedByteArray()
var bins := {}
var left := 0
var pile_begin := 0
var relic_begin := 0
var remote_begin := 0
var lane_ids := PackedInt32Array()
var live_lane := 0
var live_pile := 0

func setup(room: int, seed_value: int, count_override := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + room * 1259
	var size := count_override if count_override > 0 else (LOBBY if room == 0 else DANCE)
	points.resize(size)
	alive.resize(size)
	alive.fill(1)
	left = size
	pile_begin = size
	relic_begin = size
	remote_begin = size
	if room == 1:
		pile_begin = size - PILE
		relic_begin = pile_begin - 32
		remote_begin = relic_begin - 32
	var lobby_centers := [Vector2(-3, 3), Vector2(2, 1), Vector2(-5, -3), Vector2(4, -4), Vector2(0, -7), Vector2(-1, 5)]
	var dance_centers := [Vector2(-8, 3), Vector2(-4, 1), Vector2(0, -4), Vector2(4, 1), Vector2(8, -3), Vector2(0, 5), Vector2(-3, -8)]
	for id in size:
		var point: Vector2
		if id >= pile_begin:
			point = FAN_PILE + scatter(rng, Vector2(1.5, 0.85))
		elif id >= relic_begin:
			point = RELIC + scatter(rng, Vector2(0.9, 0.8))
		elif id >= remote_begin:
			point = REMOTE + scatter(rng, Vector2(0.9, 0.75))
		elif room == 1 and id < 176:
			point = Vector2(rng.randf_range(-1.08, 1.08), rng.randf_range(-7.3, 2.32))
		elif room == 1 and count_override > DANCE and id >= DANCE - PILE - 64:
			point = Vector2(rng.randf_range(-STRESS_WIDTH * 0.48, STRESS_WIDTH * 0.48),
				rng.randf_range(-STRESS_DEPTH * 0.48, STRESS_DEPTH * 0.48))
		elif room == 0:
			point = lobby_centers[id % lobby_centers.size()] + scatter(rng, Vector2(2.9, 2.5))
		else:
			point = dance_centers[id % dance_centers.size()] + scatter(rng, Vector2(3.0, 2.7))
		points[id] = point
		if room == 1 and id < pile_begin and in_lane(point):
			lane_ids.append(id)
	live_lane = lane_ids.size()
	live_pile = points.size() - pile_begin
	reindex()

func scatter(rng: RandomNumberGenerator, spread: Vector2) -> Vector2:
	return Vector2(rng.randfn(0.0, 0.43), rng.randfn(0.0, 0.43)).clamp(Vector2.ONE * -0.98, Vector2.ONE * 0.98) * spread

func key(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.y / CELL))

func reindex() -> void:
	bins.clear()
	for id in points.size():
		var cell := key(points[id])
		if not bins.has(cell):
			bins[cell] = PackedInt32Array()
		bins[cell].append(id)

func nearby(point: Vector2, radius: float, limit: int, floor_locked := false) -> PackedInt32Array:
	var result := PackedInt32Array()
	var first := key(point - Vector2.ONE * radius)
	var last := key(point + Vector2.ONE * radius)
	var radius_sq := radius * radius
	var nearest := -1
	var nearest_distance := radius_sq
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			for id in bins.get(Vector2i(x, y), PackedInt32Array()):
				if not alive[id] or (floor_locked and id >= pile_begin):
					continue
				var distance := point.distance_squared_to(points[id])
				if distance > radius_sq:
					continue
				if limit == 1:
					if distance < nearest_distance:
						nearest = id
						nearest_distance = distance
				else:
					result.append(id)
					if result.size() == limit:
						return result
	if nearest >= 0:
		result.append(nearest)
	return result

func remove(ids: PackedInt32Array, limit: int) -> PackedInt32Array:
	var removed := PackedInt32Array()
	for id in ids:
		if removed.size() >= limit:
			break
		if id >= 0 and id < alive.size() and alive[id] == 1:
			alive[id] = 0
			left -= 1
			if id >= pile_begin:
				live_pile -= 1
			elif remote_begin != points.size() and in_lane(points[id]):
				live_lane -= 1
			removed.append(id)
	return removed

func remaining(first: int, end: int) -> int:
	var count := 0
	for id in range(first, end):
		count += alive[id]
	return count

func in_lane(point: Vector2) -> bool:
	return absf(point.x) < 1.22 and point.y > -7.75 and point.y < 2.78

func lane_obstructions() -> int:
	return live_lane

func lane_destination(id: int) -> Vector2:
	var offset := id - pile_begin
	return Vector2(-0.9 + (offset % 16) * 0.118, -7.5 + floori(offset / 16.0) * 0.69) + Vector2(sin(id * 2.15), cos(id * 6.31)) * 0.13

func move_pile() -> void:
	var old_cells := {}
	for id in range(pile_begin, points.size()):
		old_cells[key(points[id])] = true
		points[id] = lane_destination(id)
	for cell in old_cells:
		var stationary := PackedInt32Array()
		for id in bins[cell]:
			if id < pile_begin:
				stationary.append(id)
		if stationary.is_empty():
			bins.erase(cell)
		else:
			bins[cell] = stationary
	for id in range(pile_begin, points.size()):
		var cell := key(points[id])
		if not bins.has(cell):
			bins[cell] = PackedInt32Array()
		bins[cell].append(id)

func restore(data: PackedByteArray) -> void:
	if data.size() != points.size():
		return
	alive = data
	left = 0
	for present in alive:
		left += present
	live_lane = 0
	for id in lane_ids:
		live_lane += alive[id]
	live_pile = remaining(pile_begin, points.size())

