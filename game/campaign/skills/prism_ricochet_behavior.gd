class_name PrismRicochetBehavior
extends RefCounted

const Surface = preload("res://game/campaign/room_surface.gd")
const BOUNCES := [0, 3, 5, 7, 9, 11, 14]
const HOP_RANGE := [0.0, 7.0, 9.0, 11.0, 13.0, 15.5, 18.0]
const SPLASH_RADIUS := [0.0, 1.6, 2.0, 2.4, 2.9, 3.4, 4.0]
const MIN_HOP := 1.8
const SPARSE_PERCENT := 2


static func _fresh(point: Vector2, chain: Array[Vector3]) -> bool:
	for old in chain:
		if point.distance_squared_to(Vector2(old.x, old.z)) < MIN_HOP * MIN_HOP:
			return false
	return true


static func _hotel_target(paper, chain: Array[Vector3], reach: float, locked: bool,
		excluded: Callable, eye: Vector3) -> Vector3:
	var origin := Vector2(chain[-1].x, chain[-1].z)
	var best := reach * reach
	var result := Vector3.INF
	var low: Vector2i = paper.key(origin - Vector2.ONE * reach)
	var high: Vector2i = paper.key(origin + Vector2.ONE * reach)
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			for id in paper.bins.get(Vector2i(x, z), []):
				if not paper.alive[id] or (locked and id >= paper.pile_begin):
					continue
				var p: Vector2 = paper.points[id]
				var d := p.distance_squared_to(origin)
				if d > best or not _fresh(p, chain) or (excluded.is_valid() and excluded.call(id)):
					continue
				var target := Vector3(p.x, paper.heights[id] + 0.016, p.y)
				if eye.is_finite() and not paper.clear_sight(eye, target):
					continue
				best = d
				result = target
	return result


static func execute_hotel(paper_field, aim_point: Vector3, tier: int, power_per_hop: int,
		bag_space: int, ledger = null, eye := Vector3.INF) -> Dictionary:
	tier = clampi(tier, 1, 6)
	var radius: float = SPLASH_RADIUS[tier]
	var ids := PackedInt32Array()
	var chain: Array[Vector3] = []
	var point := aim_point
	var locked := false
	var excluded := Callable()
	var reason := "Room clear" if paper_field.left <= 0 else ("Bag full" if bag_space <= 0 else "Aim at paper")
	if ledger != null:
		if ledger.fields[ledger.room] != paper_field or ledger.unload_elapsed >= 0.0:
			point = Vector3.INF
		locked = ledger.room == 1 and not ledger.fan
		excluded = ledger.loose_exclusion()
	for i in range(BOUNCES[tier]):
		var limit := mini(power_per_hop, bag_space - ids.size())
		if limit <= 0 or paper_field.left <= 0 or not point.is_finite():
			break
		if i > 0:
			point = _hotel_target(paper_field, chain, HOP_RANGE[tier], locked, excluded, eye)
			if not point.is_finite():
				break
		var candidates: PackedInt32Array = paper_field.exposed(Vector2(point.x, point.z),
				radius, limit, locked, false, excluded, eye)
		if candidates.is_empty():
			break
		var removed: PackedInt32Array = ledger._commit_pickup(candidates) if ledger != null else paper_field.remove(candidates, limit)
		if removed.is_empty():
			break
		ids.append_array(removed)
		chain.append(point)
	return {"ok": not ids.is_empty(), "taken": ids.size(), "ids": ids, "hit": aim_point,
			"chain": chain, "radius": radius, "reason": reason if ids.is_empty() else ""}


# A long chain can scan most of a nearly empty hall for every bounce.
# Keep occupied slots in grid order for this cast. Empty hosts may still
# point to a displaced pile, and a later hop must recheck its live depth.
static func _occupied_slots(field) -> PackedInt32Array:
	var slots := PackedInt32Array()
	var depths: PackedInt32Array = field.remaining
	var links: PackedInt32Array = field.links
	var displaced: bool = field.access != null and field.fringe_recipe != field.MAP_FRINGE
	for i in depths.size():
		if depths[i] > 0 or (displaced and links[i] > 0):
			slots.append(i)
	return slots


# Expand only on sparse floors. On dense maps most hops end in the first square.
static func _tour_target(field, chain: Array[Vector3], reach: float, eye: Vector3,
		occupied: PackedInt32Array, empty_rows := PackedInt32Array()) -> Vector3:
	var origin := Vector2(chain[-1].x, chain[-1].z)
	var scan := 2.2
	var centers: PackedVector2Array = field.centers
	var depths: PackedInt32Array = field.remaining
	var pitch: float = field.PITCH
	var displaced: bool = field.access != null and field.fringe_recipe != field.MAP_FRINGE
	var links: PackedInt32Array = field.links
	var width: int = field.cols
	var sparse := not occupied.is_empty()
	var edge: float = field.open_min_z
	var min_x: float = field.min_x
	var previous := MIN_HOP
	var regular := not sparse and not displaced
	var mapped: bool = regular and field.fringe_recipe == field.MAP_FRINGE and not field.sight_box.has_area()
	var earlier := PackedVector2Array()
	for j in chain.size()-1:
		earlier.append(Vector2(chain[j].x, chain[j].z))
	while true:
		# Reuse the disc's exact fixture and contour tests. Eliminate
		# far-away edges once per search, instead of once per contender.
		var sight: Surface.BrushSight
		if mapped:
			sight = field.floor_area.brush_sight(eye, origin, scan + pitch)
		var best := scan * scan
		var result := Vector3.INF
		var x0 := maxi(0, floori((origin.x - scan - field.min_x) / pitch))
		var x1 := mini(width - 1, floori((origin.x + scan - field.min_x) / pitch))
		var z0 := maxi(0, floori((maxf(field.open_min_z, origin.y - scan) - field.min_z) / pitch))
		var z1 := mini(field.rows - 1, floori((origin.y + scan - field.min_z) / pitch))
		for row in range(z0, z1 + 1):
			var offset := row * width
			var first := offset + x0
			var stop := offset + x1 + 1
			if sparse:
				first = occupied.bsearch(first)
				stop = occupied.bsearch(stop)
			# For a regular grid, later squares only need the annulus
			# outside the last failed search. Trim the far edge as the
			# best distance falls, keeping row order and last-wins ties.
			var gap := stop
			var resume := stop
			if regular:
				var dz := centers[offset].y - origin.y
				var half := sqrt(maxf(0.0,best-dz*dz))
				first = maxi(first,offset+floori((origin.x-half-min_x)/pitch)-1)
				stop = mini(stop,offset+floori((origin.x+half-min_x)/pitch)+2)
				if not empty_rows.is_empty() and empty_rows[2*row+1] > first and empty_rows[2*row] < stop:
					gap = maxi(first,empty_rows[2*row])
					resume = empty_rows[2*row+1]
				else:
					var inner := sqrt(maxf(0.0,previous*previous-dz*dz))
					gap = mini(stop,offset+floori((origin.x-inner-min_x)/pitch)+2)
					resume = maxi(gap,offset+floori((origin.x+inner-min_x)/pitch)-1)
			for part in (2 if resume < stop else 1):
				for i in range(first if part == 0 else resume, gap if part == 0 else stop):
					var slot := occupied[i] if sparse else i
					var c: int = field.visible_column(slot) if displaced and links[slot] != 0 else slot
					if c < 0 or depths[c] <= 0:
						continue
					var p := centers[c]
					var d := origin.distance_squared_to(p)
					if d > best or d < MIN_HOP * MIN_HOP or p.y < edge:
						continue
					var fresh := true
					for old in earlier:
						if p.distance_squared_to(old) < MIN_HOP * MIN_HOP:
							fresh = false
							break
					if not fresh:
						continue
					if sight:
						if not sight.clear(p, depths[c] * field.rise):
							continue
					elif field._behind(eye, c):
						continue
					best = d
					result = Vector3(p.x, depths[c] * field.rise, p.y)
		if result.is_finite() or scan >= reach:
			return result
		previous = scan
		scan = minf(reach, scan * 2.0)
	return Vector3.INF


static func execute_tour(field, eye: Vector3, direction: Vector3, tier: int,
		power_per_hop: int, bag_space: int, core := false) -> Dictionary:
	tier = clampi(tier, 1, 6)
	field.taken.clear()
	field.dirty_prefix = 0
	var radius: float = SPLASH_RADIUS[tier]
	var reason := "Room clear" if field.live_count <= 0 else ("Bag full" if bag_space <= 0 else "Aim at paper")
	var chain: Array[Vector3] = []
	var hit := Vector3.INF
	var taken := 0
	var pulse: int = field.pulse
	var occupied := PackedInt32Array()
	if eye.is_finite() and direction.is_finite() and eye.z >= field.open_min_z and mini(power_per_hop, bag_space) > 0:
		hit = field.aim(eye, direction, 14.0)
	if hit.is_finite():
		var empty_rows := PackedInt32Array()
		if field.fringe_recipe == field.MAP_FRINGE:
			empty_rows.resize(2 * field.rows)
		for i in range(BOUNCES[tier]):
			var limit := mini(power_per_hop, bag_space - taken)
			if limit <= 0 or field.live_count <= 0:
				break
			# Index once, only if the first hit left room for a long chain.
			if i == 1 and tier >= 4 and field.live_count * 100 <= field.total * SPARSE_PERCENT:
				occupied = _occupied_slots(field)
			var point := hit if i == 0 else _tour_target(field, chain, HOP_RANGE[tier], eye, occupied, empty_rows)
			if not point.is_finite():
				break
			var amount: int = field._take_disc(eye, point, limit, radius, core, 0.0, false, empty_rows)
			if amount <= 0:
				break
			taken += amount
			chain.append(point)
	# _take_disc appends triples. Its single-disc dirty prefix cannot cover later hops.
	field.dirty_prefix = 0
	if taken > 0:
		field.last_hit = hit
		field.last_take = taken
		field.pulse = pulse + 1
	return {"ok": taken > 0, "taken": taken, "hit": hit, "chain": chain,
			"radius": radius, "reason": "" if taken > 0 else reason}
