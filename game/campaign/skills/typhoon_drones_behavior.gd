class_name TyphoonDronesBehavior
extends RefCounted

const Sweep = preload("res://game/campaign/skills/annihilator_behavior.gd")
const DURATIONS := [0.0, 5.0, 6.2, 7.5, 9.0, 10.5, 12.0]
const PATCH := 1.6


static func stage_drone_count(tier: int) -> int:
	return clampi(tier, 0, 6)


static func stage_duration(tier: int) -> float:
	return DURATIONS[clampi(tier, 0, 6)]


# Keep a real crest under the nozzle. An averaged centroid can lie on a spent tile.
class Pile:
	var mass := 0
	var peak := Vector3.ZERO
	var best := -INF

	func add(point: Vector2, height: float, units: int, center: Vector2) -> void:
		add_patch(point, height, units, height - 0.09 * point.distance_squared_to(center))

	func add_patch(point: Vector2, height: float, units: int, rank: float) -> void:
		mass += units
		if rank > best:
			best = rank
			peak = Vector3(point.x, height, point.y)


static func _record(piles: Dictionary, point: Vector2, height: float, units: int) -> void:
	var key := Vector2i((point / PATCH).floor())
	if not piles.has(key):
		piles[key] = Pile.new()
	var pile: Pile = piles[key]
	pile.add(point, height, units, (Vector2(key) + Vector2.ONE * 0.5) * PATCH)


static func _choose(piles: Dictionary, count: int, field = null) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var candidates := piles.values()
	while result.size() < count and not candidates.is_empty():
		var winner := -1
		var high := -1.0
		for i in candidates.size():
			var pile: Pile = candidates[i]
			var spacing := 36.0
			for other in result:
				var d := other - pile.peak
				spacing = minf(spacing, d.x*d.x + d.z*d.z)
			if spacing < PATCH * PATCH:
				continue
			var score := sqrt(float(pile.mass)) * spacing
			if score > high:
				high = score
				winner = i
		if winner < 0:
			break
		var chosen: Pile = candidates.pop_at(winner)
		if field != null:
			var eye := chosen.peak + Vector3.UP * 2.2
			if not field.aim(eye, Vector3.DOWN, 14.0).is_finite():
				continue
		result.append(chosen.peak)
	return result


static func find_swarm_targets_hotel(paper_field, origin: Vector3, count: int,
		max_range: float, ledger = null) -> Array[Vector3]:
	if count <= 0 or max_range <= 0.0 or paper_field.left <= 0 or not origin.is_finite():
		return []
	var locked := false
	var excluded := Callable()
	if ledger != null:
		if ledger.fields[ledger.room] != paper_field or ledger.unload_elapsed >= 0.0:
			return []
		locked = ledger.room == 1 and not ledger.fan
		excluded = ledger.loose_exclusion()
	var piles := {}
	var center := Vector2(origin.x, origin.z)
	var points: PackedVector2Array = paper_field.points
	var alive: PackedByteArray = paper_field.alive
	var heights: PackedFloat32Array = paper_field.heights
	var end: int = paper_field.pile_begin if locked else points.size()
	# Same loose-paper filters as exposed(), without sorting every sheet in the room.
	for id in end:
		if not alive[id] or center.distance_squared_to(points[id]) > max_range * max_range:
			continue
		if excluded.is_valid() and excluded.call(id):
			continue
		_record(piles, points[id], heights[id], 1)
	return _choose(piles, count)


static func find_swarm_targets_tour(field, origin: Vector3, count: int,
		max_range: float) -> Array[Vector3]:
	if count <= 0 or max_range <= 0.0 or field.live_count <= 0 or not origin.is_finite():
		return []
	var piles := {}
	var center := Vector2(origin.x, origin.z)
	var points: PackedVector2Array = field.centers
	var remaining: PackedInt32Array = field.remaining
	var rise: float = field.rise
	var edge: float = field.open_min_z
	if field.fringe_recipe == field.MAP_FRINGE:
		_scan_rows(piles, points, remaining, field.cols, rise, edge, center, max_range * max_range)
		return _choose(piles, count, field)
	for i in remaining.size():
		if remaining[i] <= 0:
			continue
		var point := points[i]
		if point.y >= edge and center.distance_squared_to(point) <= max_range * max_range:
			_record(piles, point, remaining[i] * rise, remaining[i])
	return _choose(piles, count, field)


# Mapped rooms never displace a stack. Each row crosses the same patches,
# so we can merge 16 columns at a time and preserve the old order for ties.
static func _scan_rows(piles: Dictionary, points: PackedVector2Array, remaining: PackedInt32Array,
		width: int, rise: float, edge: float, center: Vector2, max_d2: float) -> void:
	var ends := PackedInt32Array()
	for x in range(1,width):
		if floori(points[x].x / PATCH) != floori(points[x-1].x / PATCH):
			ends.append(x)
	ends.append(width)
	for row in range(0,points.size(),width):
		if points[row].y < edge:
			continue
		var start := row
		for end in ends:
			var key := Vector2i((points[start] / PATCH).floor())
			var focus := (Vector2(key) + Vector2.ONE * 0.5) * PATCH
			var peak := -1
			var best := -INF
			var mass := 0
			for i in range(start, row + end):
				if remaining[i] <= 0 or points[i].distance_squared_to(center) > max_d2:
					continue
				mass += remaining[i]
				var rank := remaining[i] * rise - 0.09 * points[i].distance_squared_to(focus)
				if rank > best:
					best = rank
					peak = i
			if peak >= 0:
				if not piles.has(key):
					piles[key] = Pile.new()
				var pile: Pile = piles[key]
				pile.add_patch(points[peak], remaining[peak] * rise, mass, best)
			start = row + end


static func pulse_hotel(paper_field, target_pos: Vector3, power: int, bag_space: int,
		radius: float, ledger = null, eye := Vector3.INF) -> Dictionary:
	return Sweep.execute_hotel(paper_field, target_pos, power, bag_space, radius, ledger, eye)


static func pulse_tour(field, target_pos: Vector3, power: int, bag_space: int,
		radius: float, core := false) -> Dictionary:
	return Sweep.execute_tour(field, target_pos + Vector3.UP * 2.2, Vector3.DOWN,
			power, bag_space, radius, core)
