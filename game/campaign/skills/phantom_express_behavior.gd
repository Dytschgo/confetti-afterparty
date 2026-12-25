class_name PhantomExpressBehavior
extends RefCounted

const CORRIDOR_LENGTH := [0.0, 10.0, 14.0, 18.0, 23.0, 28.0, 34.0]
const CORRIDOR_WIDTH := [0.0, 2.2, 2.8, 3.4, 4.1, 4.8, 5.6]
const SAMPLES := [0, 6, 7, 8, 9, 10, 12]


static func _route(start: Vector3, direction: Vector3, tier: int, left: int, space: int) -> Dictionary:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if not flat.is_finite() or flat.is_zero_approx() or not start.is_finite():
		flat = Vector3.ZERO
	else:
		flat = flat.normalized()
	var length: float = CORRIDOR_LENGTH[tier]
	var finish := start + flat * length
	var reason := "Room clear" if left <= 0 else ("Bag full" if space <= 0 else "Aim at paper")
	return {"ok": false, "taken": 0, "hit": start.lerp(finish, 0.5), "start": start,
			"end": finish, "dir": flat, "length": length, "width": CORRIDOR_WIDTH[tier], "reason": reason}


# Give each station a share before recycling any unused capacity on the return pass.
static func _sweep(route: Dictionary, stations: Array[Vector3], budget: int, collect: Callable) -> void:
	for pass_index in 2:
		for i in stations.size():
			var left: int = budget - route.taken
			if left <= 0:
				return
			var limit := ceili(float(left) / (stations.size() - i)) if pass_index == 0 else left
			var n: int = collect.call(stations[i], limit)
			if n > 0:
				route.taken += n
				route.ok = true
				route.reason = ""


static func _stations(route: Dictionary, tier: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var start: Vector3 = route.start
	var count: int = SAMPLES[tier]
	for i in count:
		points.append(start.lerp(route.end, (i + 0.5) / count))
	return points


static func execute_hotel(paper_field, start_pos: Vector3, forward_dir: Vector3, tier: int,
		power_budget: int, bag_space: int, ledger = null, eye := Vector3.INF) -> Dictionary:
	tier = clampi(tier, 1, 6)
	var route := _route(start_pos, forward_dir, tier, paper_field.left, bag_space)
	var ids := PackedInt32Array()
	route.ids = ids
	var budget := mini(power_budget, bag_space)
	if budget <= 0 or route.dir == Vector3.ZERO or paper_field.left <= 0:
		return route
	if ledger != null and (ledger.fields[ledger.room] != paper_field or ledger.unload_elapsed >= 0.0):
		return route
	var locked: bool = ledger != null and ledger.room == 1 and not ledger.fan
	var excluded: Callable = ledger.loose_exclusion() if ledger != null else Callable()
	var radius: float = route.width * 0.5
	var collect := func(point: Vector3, limit: int) -> int:
		var candidates: PackedInt32Array = paper_field.exposed(Vector2(point.x, point.z),
				radius, limit, locked, false, excluded, eye)
		if candidates.is_empty():
			return 0
		var removed: PackedInt32Array = ledger._commit_pickup(candidates) if ledger != null else paper_field.remove(candidates, limit)
		ids.append_array(removed)
		return removed.size()
	_sweep(route, _stations(route, tier), budget, collect)
	route.ids = ids
	return route


static func execute_tour(field, eye: Vector3, direction: Vector3, tier: int,
		power_budget: int, bag_space: int, core := false) -> Dictionary:
	tier = clampi(tier, 1, 6)
	field.taken.clear()
	field.dirty_prefix = 0
	var start := Vector3(eye.x, 0.0, eye.z)
	var route := _route(start, direction, tier, field.live_count, bag_space)
	var budget := mini(power_budget, bag_space)
	if budget <= 0 or route.dir == Vector3.ZERO or field.live_count <= 0 or not eye.is_finite():
		return route
	var low := Vector2(field.min_x, maxf(field.min_z, field.open_min_z))
	var high := Vector2(field.min_x + field.cols * field.PITCH, field.min_z + field.rows * field.PITCH)
	if not Rect2(low, high - low).has_point(Vector2(start.x, start.z)):
		return route
	# Clip once so even a short strip next to a shutter gets a brush centre.
	var flat: Vector3 = route.dir
	var distance: float = route.length
	for axis in [0, 1]:
		var origin: float = start.x if axis == 0 else start.z
		var velocity: float = flat.x if axis == 0 else flat.z
		if not is_zero_approx(velocity):
			var edge: float = high[axis] if velocity > 0.0 else low[axis]
			distance = minf(distance, (edge - origin) / velocity)
	if distance <= 0.0:
		return route
	route.length = distance
	route.end = start + flat * distance
	route.hit = start + flat * distance * 0.5
	var radius: float = route.width * 0.5
	var pulse: int = field.pulse
	var collect := func(point: Vector3, limit: int) -> int:
		return field._take_disc(eye, point, limit, radius, core)
	_sweep(route, _stations(route, tier), budget, collect)
	field.dirty_prefix = 0
	if route.ok:
		field.last_hit = route.hit
		field.last_take = route.taken
		field.pulse = pulse + 1
	return route
