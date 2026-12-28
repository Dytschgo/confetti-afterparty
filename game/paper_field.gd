extends RefCounted

const HotelAccess = preload("res://game/campaign/hotel_access.gd")
const Identity = preload("res://game/campaign/venue_identity.gd")
const FRINGE := HotelAccess.FRINGE
# Keep the legacy CampaignBank donor footprint stable without a circular preload.
const LEGACY_BANK := Rect2(-5.25, 1.5, 4.0, 4.0)
const CELL := 1.6
const LOBBY := Identity.LOBBY
const DANCE := Identity.DANCE
const PILE := 240
const MAX_STACK_HEIGHT := 0.86
const STACK_CELL := 0.16
const RELIC := Vector2(-5.7, -2.5)
const REMOTE := Vector2(6.5, -5.5)
const FAN_PILE := Vector2(6.8, -8.3)
const RUNWAY_PAPER := 176
const RELIC_BANK_DONORS := 192
const BANK_LAYER_ENDS := [0.29, 0.51, 0.68, 0.81, 0.90, 0.97, 1.0]
const GOLDEN_ANGLE := 2.39996323
const LOBBY_CENTERS := [Vector2(-3, 3), Vector2(2, 1), Vector2(-5, -3), Vector2(4, -4), Vector2(0, -7), Vector2(-1, 5)]
const DANCE_CENTERS := [Vector2(-8, 3), Vector2(-4, 1), Vector2(0, -4), Vector2(4, 1), Vector2(8, -3), Vector2(0, 5), Vector2(-3, -8)]
const DENSE_DANCE_DRIFTS := [Vector2(-8.4, 2.0), Vector2(-4.0, -4.0), Vector2(2.7, -2.0), Vector2(7.4, 3.6),
	Vector2(8.8, -3.5), Vector2(-2.2, 4.5), Vector2(-3.7, -7.4), Vector2(3.8, 6.4)]
const DENSE_LOBBY_DRIFTS := [Vector2(-3, 3), Vector2(2.5, 1.0), Vector2(-4.4, -2.8), Vector2(4.5, -4.0),
	Vector2(4.0, 5.6), Vector2(-3.8, -6.9)]

var access: HotelAccess
var layout := 0
var points := PackedVector2Array()
const Finish = preload("res://game/campaign/paper_finish.gd")
# Mark the original dance floor IDs before the fan blows. Their charge
# travels with them, including after reconstruction from an old save.
var cling := PackedByteArray()
var heights := PackedFloat32Array()
var alive := PackedByteArray()
var bins := {}
var stack_columns := {}
var stack_tops := {}
var bank_papers := {}
var left := 0
# Reuse an unchanged hover, including a miss. Only exclusion-free fields
# are cacheable: the separate trial banks can move independently.
var _hover_point := Vector2.INF
var _hover_eye := Vector3.INF
var _hover_radius := 0.0
var _hover_locked := false
var _hover_hit := false
var pile_begin := 0
var relic_begin := 0
var remote_begin := 0
var lane_ids := PackedInt32Array()
var live_lane := 0
var fan_wake := false
var live_pile := 0

static func valid_layout(data: Dictionary) -> bool:
	if not data.has("paper_layout"):
		return true
	var value: Variant = data.paper_layout
	return (value is int or value is float) and value == FRINGE

func setup(room: int, seed_value: int, count_override := 0, paper_layout := 0) -> void:
	layout = paper_layout
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + room * 1259
	var stress_rng := RandomNumberGenerator.new()
	stress_rng.seed = rng.seed + 700057
	var normal_size := LOBBY if room == 0 else DANCE
	var size := count_override if count_override > 0 else normal_size
	points.resize(size)
	heights.resize(size)
	heights.fill(0.0)
	alive.resize(size)
	alive.fill(1)
	bank_papers.clear()
	left = size
	pile_begin = size
	relic_begin = size
	remote_begin = size
	if room == 1:
		pile_begin = size - PILE
		relic_begin = pile_begin - 32
		remote_begin = relic_begin - 32
	var regular_count := normal_size if room == 0 else DANCE - PILE - 64
	var dense_centers := DENSE_LOBBY_DRIFTS if room == 0 else DENSE_DANCE_DRIFTS
	var authored_banks := room == 1 and size >= DANCE
	var scatter_end := relic_begin if authored_banks else size
	for id in scatter_end:
		var point: Vector2
		var height := 0.0
		if id >= pile_begin:
			point = FAN_PILE + scatter(rng, Vector2(1.5, 0.85))
			height = drift_height(point - FAN_PILE, Vector2(1.62, 0.92), 0.40, id - size)
		elif id >= relic_begin:
			point = RELIC + scatter(rng, Vector2(0.9, 0.8))
			height = drift_height(point - RELIC, Vector2(0.98, 0.86), 0.13, id - size)
		elif id >= remote_begin:
			point = REMOTE + scatter(rng, Vector2(0.9, 0.75))
			height = drift_height(point - REMOTE, Vector2(0.98, 0.81), 0.13, id - size)
		elif room == 1 and id < RUNWAY_PAPER:
			point = Vector2(rng.randf_range(-1.08, 1.08), rng.randf_range(-7.3, 2.32))
		elif id >= regular_count:
			var patch: int = (id - regular_count) % dense_centers.size()
			var spread := Vector2(1.50 + float(patch % 3) * 0.14, 1.12 + float(patch % 2) * 0.21)
			var offset := scatter(stress_rng, spread)
			point = dense_centers[patch] + offset
			height = drift_height(offset, spread, MAX_STACK_HEIGHT - float(patch % 3) * 0.11, id)
		elif room == 0:
			var offset := scatter(rng, Vector2(2.9, 2.5))
			point = LOBBY_CENTERS[id % LOBBY_CENTERS.size()] + offset
			height = drift_height(offset, Vector2(1.12, 0.90), 0.09, id)
		else:
			var offset := scatter(rng, Vector2(3.0, 2.7))
			point = DANCE_CENTERS[id % DANCE_CENTERS.size()] + offset
			height = drift_height(offset, Vector2(1.24, 1.05), 0.15, id)
		points[id] = point
		heights[id] = height
	if authored_banks:
		place_dance_banks(regular_count, seed_value)
	# Preserve every RNG draw, donor choice and spent-mask index before adjusting
	# blocked pieces. The other pieces stay where players last saw them.
	access = HotelAccess.new(room,layout)
	for id in size:
		if not access.open_floor(points[id]):
			points[id] = _rehome(id, room)
	if layout == FRINGE:
		_spill(room,seed_value)
	cling.clear()
	if room==1 and size==DANCE:
		var pattern := Finish.new(1,seed_value)
		pattern.paint(points)
		cling = pattern.tags
	live_pile = points.size() - pile_begin
	reindex()

# Let small pockets drift up to the two exposed seat ends and table rim.
# Use the same nearby loose IDs. Never draw from the opening centre lane,
# raised banks, buried finds, or either of the saved gameplay regions.
func _spill(room: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 770041 + room
	var seats := HotelAccess.LOBBY_SEATS if room == 0 else HotelAccess.CLUB_SEATS
	var x := 7.1 if room == 0 else 10.63
	var moved := {}
	for z: float in seats:
		var seat := Vector2(x,z)
		var loose := PackedInt32Array()
		for id in range(remote_begin-1,-1,-1):
			var p := points[id]
			if heights[id]>0 or bank_papers.has(id) or moved.has(id):
				continue
			if p.x<(2.9 if room == 0 else 4.1) or absf(p.y-z)>3.7:
				continue
			if room == 1 and (id<RUNWAY_PAPER or in_lane(p) or LEGACY_BANK.has_point(p)):
				continue
			# Keep the original groups around the remote and the Skate.
			if room == 1 and (p.distance_to(REMOTE)<1.1 or p.distance_to(RELIC)<1.1):
				continue
			loose.append(id)
		var used := 0
		for offset: Vector2 in [Vector2(-1.23,-1.16),Vector2(-2.23,0.04),
				Vector2(-1.34,1.19),Vector2(-0.48,-1.86),Vector2(-0.57,1.85)]:
			var pocket := seat+offset+scatter(rng,Vector2(0.20,0.21))
			for i in rng.randi_range(2,5):
				if used>=loose.size():
					break
				var target := pocket+scatter(rng,Vector2(0.51,0.43))
				if access.open_floor(target):
					points[loose[used]] = target
					moved[loose[used]] = true
					used += 1

func _rehome(id: int, room: int) -> Vector2:
	var original := points[id]
	var phase := GOLDEN_ANGLE * float(id)
	if id >= pile_begin:
		# Return the few outer scraps clear of the trolley to the same drift.
		return Vector2(6.40, -8.06) + Vector2.from_angle(phase) * (0.24 + 0.16 * sin(phase * 0.6))
	# Search a widening spiral. Never move a paper into/out of either
	# saved gameplay region, even for layouts with extra stress-test drifts.
	for step in range(1, 49):
		var p := original + Vector2.from_angle(phase + step * GOLDEN_ANGLE) * (0.11 * step)
		if access.open_floor(p) and (room == 0 or (in_lane(p) == in_lane(original) \
				and LEGACY_BANK.has_point(p) == LEGACY_BANK.has_point(original))):
			return p
	# Fallback positions are in the same membership class, clear of solids.
	if room == 1:
		if in_lane(original):
			return Vector2(0.65, 0.0) + Vector2.from_angle(phase) * 0.3
		if LEGACY_BANK.has_point(original):
			return Vector2(-2.0, 2.5) + Vector2.from_angle(phase) * 0.3
	return Vector2(3, 2) + Vector2.from_angle(phase)

func clear_sight(eye: Vector3, target: Vector3) -> bool:
	return access.clear_sight(eye, target)

func place_dance_banks(regular_count: int, seed_value: int) -> void:
	var skate_ids := PackedInt32Array(range(relic_begin, pile_begin))
	# Keep the skate IDs low in the bank. Pull in floor paper from outside the runway
	# so old masks still mark the same IDs collected and keep the same runway count.
	var bank_size := skate_ids.size() + RELIC_BANK_DONORS
	for id in range(RUNWAY_PAPER, regular_count):
		if not in_lane(points[id]):
			skate_ids.append(id)
			if skate_ids.size() == bank_size:
				break
	place_bank(skate_ids, RELIC, Vector2(1.08, 0.72), -0.32, 0.55, seed_value + 500911)
	place_bank(PackedInt32Array(range(pile_begin, points.size())), FAN_PILE + Vector2(-0.20, 0.13),
		Vector2(0.84, 0.64), -0.45, 0.66, seed_value + 600011)

func place_bank(ids: PackedInt32Array, center: Vector2, spread: Vector2, turn: float, peak: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var edge_phase := rng.randf_range(0.0, TAU)
	var first := 0
	for layer in BANK_LAYER_ENDS.size():
		var end := roundi(float(ids.size()) * BANK_LAYER_ENDS[layer])
		var rise := float(layer) / float(BANK_LAYER_ENDS.size() - 1)
		# Jitter the paper across successively smaller, off-center layers to make a sloped bank.
		var extent := sqrt(1.0 - 0.97 * pow(rise, 1.25))
		var lean := Vector2(-0.18, 0.13) * rise
		var angle := rng.randf_range(0.0, TAU)
		for index in range(first, end):
			var id := ids[index]
			var radius := sqrt((float(index - first) + rng.randf_range(0.1, 0.9)) / float(end - first))
			var heading := angle + GOLDEN_ANGLE * float(index - first) + rng.randf_range(-0.16, 0.16)
			var edge := 0.96 + 0.08 * sin(2.0 * heading + edge_phase) + 0.06 * cos(3.0 * heading)
			var offset := Vector2.from_angle(heading) * radius * extent * edge + lean
			points[id] = center + (offset * spread).rotated(turn)
			heights[id] = peak * rise * (1.0 - 0.16 * radius * radius) * rng.randf_range(0.91, 1.0)
			bank_papers[id] = true
		first = end

## The club's fan blows loose paper together during play. Only where a scrap lies
## changes, never which scraps are left: a save holds the mask alone, so a room
## opened again has its paper back where the layout put it.
func gather(ids: PackedInt32Array, center: Vector2, spread: Vector2, peak: float) -> void:
	var before := bank_papers.duplicate()
	place_bank(ids, center, spread, 0.0, peak, 41)
	bank_papers = before
	_keep_on_floor(ids, center)

## Squeezes paper sideways into a row along a line, keeping its place along it.
func rake(ids: PackedInt32Array, from: Vector2, along: Vector2) -> void:
	var across := along.orthogonal()
	for id in ids:
		var offset := points[id]-from
		var side := offset.dot(across)
		var place := from + along*offset.dot(along) + across*side*0.16
		if access.open_floor(place):
			points[id] = place
			heights[id] = 0.10 * float(posmod(id*151,257))/256.0 * (1.0-minf(1.0,absf(side)/3.0))
	reindex()

func _keep_on_floor(ids: PackedInt32Array, center: Vector2) -> void:
	for id in ids:
		for step in 12:
			if access.open_floor(points[id]):
				break
			points[id] = points[id].lerp(center,0.2)
	reindex()

func drift_height(offset: Vector2, spread: Vector2, peak: float, id: int) -> float:
	var profile := maxf(0.0, 1.0 - (offset / spread).length_squared())
	var layer := 0.12 + float(posmod(id * 151 + (id >> 4) * 29, 257)) * (0.88 / 256.0)
	var height := profile * layer * peak
	return height if height >= 0.022 else 0.0

func scatter(rng: RandomNumberGenerator, spread: Vector2) -> Vector2:
	return Vector2(rng.randfn(0.0, 0.43), rng.randfn(0.0, 0.43)).clamp(Vector2.ONE * -0.98, Vector2.ONE * 0.98) * spread

func key(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.y / CELL))

func reindex() -> void:
	_hover_point = Vector2.INF
	bins.clear()
	stack_columns.clear()
	stack_tops.clear()
	lane_ids.clear()
	live_lane = 0
	for id in points.size():
		if remote_begin != points.size() and id < pile_begin and in_lane(points[id]):
			lane_ids.append(id)
			live_lane += alive[id]
		var cell := key(points[id])
		if not bins.has(cell):
			bins[cell] = PackedInt32Array()
		bins[cell].append(id)
		if heights[id] > 0.0:
			var column := stack_key(points[id])
			if not stack_columns.has(column):
				stack_columns[column] = PackedInt32Array()
			stack_columns[column].append(id)
			if alive[id] and heights[id] > float(stack_tops.get(column, 0.0)):
				stack_tops[column] = heights[id]

func stack_key(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / STACK_CELL), floori(point.y / STACK_CELL))

func surface_height(point: Vector2, excluded := Callable()) -> float:
	var column := stack_key(point)
	var top: float = stack_tops.get(column, 0.0)
	if not excluded.is_valid() or top == 0.0:
		return top
	var visible_top := 0.0
	for id in stack_columns[column]:
		if alive[id] and heights[id] > visible_top and not excluded.call(id):
			visible_top = heights[id]
	return visible_top

func refresh_top(column: Vector2i) -> void:
	var top := 0.0
	for id in stack_columns[column]:
		if alive[id]:
			top = maxf(top, heights[id])
	if top > 0.0:
		stack_tops[column] = top
	else:
		stack_tops.erase(column)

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

# Readiness needs existence, never a target ID. Reuse the exact pickup
# query and stop at its first visible candidate, before sorting.
func has_exposed(point: Vector2, radius: float, floor_locked: bool, excluded: Callable, eye: Vector3) -> bool:
	if left == 0 or not point.is_finite():
		return false
	if _hover_point == point and _hover_eye == eye and _hover_radius == radius and _hover_locked == floor_locked and not excluded.is_valid():
		return _hover_hit
	_hover_point = Vector2.INF if excluded.is_valid() else point
	_hover_radius = radius
	_hover_eye = eye
	_hover_locked = floor_locked
	_hover_hit = not exposed(point, radius, 1, floor_locked, false, excluded, eye, true).is_empty()
	return _hover_hit

## The piece closest to the player, or -1. For the last few of a room.
func nearest(from: Vector2, floor_locked: bool, excluded := Callable()) -> int:
	var best := -1
	for id in (pile_begin if floor_locked else points.size()):
		if alive[id] and (best < 0 or from.distance_squared_to(points[id]) < from.distance_squared_to(points[best])) \
				and not (excluded.is_valid() and excluded.call(id)):
			best = id
	return best

func exposed(point: Vector2, radius: float, limit: int, floor_locked: bool, by_hand: bool,
		excluded := Callable(), eye := Vector3.INF, first_only := false) -> PackedInt32Array:
	var result := PackedInt32Array()
	var ranks := PackedFloat32Array()
	var first := key(point - Vector2.ONE * radius)
	var last := key(point + Vector2.ONE * radius)
	var radius_sq := radius * radius
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var candidates = bins.get(Vector2i(x, y))
			if candidates == null:
				continue
			for id in candidates:
				if not alive[id] or (floor_locked and id >= pile_begin):
					continue
				var distance := point.distance_squared_to(points[id])
				if distance > radius_sq or (excluded.is_valid() and excluded.call(id)):
					continue
				# A hand aims for a nearby patch. The vacuum pulls the uppermost paper across its full mouth.
				var rank := heights[id] - distance * (1.0 if by_hand else 0.0)
				if result.size() == limit and rank <= ranks[-1]:
					continue
				if eye.is_finite() and not clear_sight(eye, Vector3(points[id].x, heights[id] + 0.016, points[id].y)):
					continue
				if first_only:
					result.append(id)
					return result
				var index := result.size()
				while index > 0 and rank > ranks[index - 1]:
					index -= 1
				result.insert(index, id)
				ranks.insert(index, rank)
				if result.size() > limit:
					result.resize(limit)
					ranks.resize(limit)
	return result

func remove(ids: PackedInt32Array, limit: int) -> PackedInt32Array:
	var removed := PackedInt32Array()
	var changed_columns := {}
	for id in ids:
		if removed.size() >= limit:
			break
		if id >= 0 and id < alive.size() and alive[id] == 1:
			if heights[id] > 0.0:
				var column := stack_key(points[id])
				if heights[id] == stack_tops.get(column, 0.0):
					changed_columns[column] = true
			alive[id] = 0
			left -= 1
			if id >= pile_begin:
				live_pile -= 1
			elif remote_begin != points.size() and in_lane(points[id]):
				live_lane -= 1
			removed.append(id)
	if not removed.is_empty():
		_hover_point = Vector2.INF
	for column: Vector2i in changed_columns:
		refresh_top(column)
	return removed

func remaining(first: int, end: int) -> int:
	var count := 0
	for id in range(first, end):
		count += alive[id]
	return count

func in_lane(point: Vector2) -> bool:
	return absf(point.x) < 1.22 and point.y > -7.75 and point.y < 2.78

## The paper on the runway closest to this point, or infinity.
func nearest_in_lane(from: Vector2) -> Vector2:
	var best := Vector2.INF
	for id in lane_ids:
		if alive[id] and from.distance_squared_to(points[id]) < from.distance_squared_to(best):
			best = points[id]
	return best

func lane_obstructions() -> int:
	return live_lane

# Irregular scatter down the marked runway. Pairs of millimetres,
# indexed by the original 240 fan IDs. The coordinates are fixed save data:
# do not retune this table in place. Full Low quads clear each other by 9 mm.
const WAKE_MM := [
	167,-3713, 203,-6379, 138,-668, 5,-4705, 912,349, 409,-4545, -315,-3416, 179,-4554,
	-753,1258, 861,-3706, -884,-5357, 595,274, 843,-6599, 836,-7321, 292,-5086, 943,-1224,
	-851,-2826, -891,-4321, -939,-1897, -449,-6522, -734,-749, 540,-593, 683,-3478, 576,-3875,
	-501,1449, -221,667, -364,-189, 572,-5815, 867,1630, -224,-6838, -730,-1803, -426,-7291,
	128,-1412, 15,-3964, 42,-2911, -878,-7254, -483,-4713, -933,-699, -913,-4851, 552,-5168,
	-200,-6669, -616,-2989, -395,1158, 833,130, -354,-3868, -174,953, -896,-358, 131,-6641,
	688,-4560, -605,909, -915,-6278, -464,-6862, -724,-5524, -779,-3121, 624,-6775, -768,-5749,
	155,-1780, 50,-30, -571,2424, 949,-5485, 631,2405, 849,-3007, 66,-5434, 372,-7318,
	841,-2274, -241,1710, -68,-779, 847,-6266, -205,-1416, -72,-6256, -870,-3691, 58,712,
	-268,-4106, -559,-126, 707,-5536, -230,-4669, -489,-439, 491,637, -840,2178, -842,-2132,
	-455,-5606, -844,-6023, -896,-3438, -388,1960, -303,-6264, 720,-1796, 886,-4226, 332,-6071,
	512,-2407, 419,-4788, 216,477, -82,2204, 706,1375, -251,-588, 840,-570, -182,-5462,
	574,-4361, -963,-2400, 674,-2755, -433,-1638, -686,-6994, -364,-2876, 236,2283, -905,2433,
	-918,-4073, 777,-4988, 84,-5959, 168,-7371, 45,1990, -257,10, 489,-6347, -146,-7110,
	552,-7187, -807,1868, -484,1775, -168,-7396, 855,-6942, -508,-2021, -515,-4187, 147,-2353,
	-468,-1138, -483,-5887, -827,-1150, 175,1038, -53,1421, 727,-3233, 272,-3058, 716,-2054,
	830,-914, 384,-806, 748,-4786, 370,-3822, 281,-2700, 416,-1196, 384,-5576, -512,-5344,
	666,1773, -960,231, 928,-2581, 724,-1134, 495,913, -740,-5091, 814,-83, -134,-4319,
	748,-341, 619,1174, 423,-2079, -880,658, -327,-4919, -538,496, -841,908, 245,1257,
	-440,323, 523,2162, -93,-1085, 863,-1496, -132,-3608, 310,1825, -382,-3622, -952,-5609,
	277,763, 920,-3246, 816,-5285, -163,-2242, 499,1552, 412,-2862, -429,2179, -122,-5219,
	149,-981, 928,-3476, -107,-4968, 623,-869, -382,-4445, -797,17, 805,534, 920,1281,
	73,1794, -818,-1540, 410,-3401, -649,-6163, -739,-491, 172,-270, -619,-4361, 915,-1936,
	-214,-5928, -672,-2696, 636,-6041, -540,-1367, -426,-2361, 183,-4256, -53,267, -932,1257,
	901,-6044, 424,-1787, -672,1625, 251,1562, -724,-2414, -114,-375, -98,-2571, -68,-1591,
	126,-7064, -224,-1902, 613,-1334, -947,-6871, 461,1955, 489,-4126, -702,-3937, -679,-3618,
	-608,704, 867,-3995, 104,-2084, -725,-6582, 835,850, 84,-6175, -352,-2640, -439,-3138,
	924,-4780, 794,1961, -76,-3290, 887,-4482, 473,-1535, 549,-6572, 449,-111, 521,-3063,
	390,-6925, -842,1537, 906,-5721, -134,2430, -410,-5075, 181,205, -564,-3369, 857,2232,
	-38,-5692, -766,-4554, -359,-951, -486,103, 187,-3350, 323,-411, -674,-4842, -768,323,
]

func lane_destination(id: int) -> Vector2:
	var offset := id - pile_begin
	if fan_wake and points.size()==DANCE:
		return Vector2(WAKE_MM[2*offset],WAKE_MM[2*offset+1])*0.001
	return Vector2(-0.9 + (offset % 16) * 0.118, -7.5 + floori(offset / 16.0) * 0.69) + Vector2(sin(id * 2.15), cos(id * 6.31)) * 0.13

func move_pile() -> void:
	_hover_point = Vector2.INF
	var old_cells := {}
	var old_columns := {}
	for id in range(pile_begin, points.size()):
		old_cells[key(points[id])] = true
		if heights[id] > 0.0:
			old_columns[stack_key(points[id])] = true
			heights[id] = 0.0
		points[id] = lane_destination(id)
	for column: Vector2i in old_columns:
		var stationary := PackedInt32Array()
		for id in stack_columns[column]:
			if id < pile_begin:
				stationary.append(id)
		if stationary.is_empty():
			stack_columns.erase(column)
			stack_tops.erase(column)
		else:
			stack_columns[column] = stationary
			refresh_top(column)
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
	_hover_point = Vector2.INF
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
	for column: Vector2i in stack_columns:
		refresh_top(column)

