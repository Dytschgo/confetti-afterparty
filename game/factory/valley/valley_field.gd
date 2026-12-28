extends "res://game/scale/field.gd"
## The halls' own paper field, laid out for the Works: the same 10 cm columns,
## pieces, brush and footing. Only the shape of the floor is different.
## All places are valley metres. The terrace lies 9 m higher in its own field.
const Layout = preload("res://game/factory/valley/layout.gd")
const Mill = preload("res://game/factory/valley/mill.gd")
const STAGE := 8
## Half the inside of a workshop, and its door.
const ROOM := Vector2(11.3, 8.3)
const DOOR_HALF := 3.2
## Where paper lies in the yard, besides the roads and the workshops.
const YARD := [Rect2(-54, 8.0, 108, 10.0), Rect2(-5.3, 12, 10.6, 32), Rect2(-14.2, 38.2, 28.4, 11.6)]
## The great drifts: x, z, reach and how much of the full height.
const DRIFTS := [
	[-10.2, 42.2, 4.8, 0.9], [9.8, 43.6, 5.2, 1.0], [-27.5, 13.2, 6.2, 0.86], [27.5, 13.2, 6.2, 0.9],
	[-48.0, 14.0, 4.6, 0.6], [46.0, 14.4, 5.0, 0.66], [41.0, -76.5, 4.4, 0.8], [57.0, -65.0, 3.6, 0.7],
]
const CREST := 2.6
const LANE_EDGE := 3.4
const LANE_SWAY := 0.3
## The thin paper from the door to the trunk and on to the core, in each mill.
const ROUTES := [
	[Vector2(-3.0, 3.4), Vector2(0.5, 1.5), Vector2(5, -1.4)],
	[Vector2(3.0, 3.4), Vector2(-0.5, 1.5), Vector2(-5, -1.4)],
	[Vector2(1.4, -3.0), Vector2(-0.4, 2.5), Vector2(-3.0, 5.4), Vector2(-5, 5.3)],
	[Vector2(-4.4, -2.2), Vector2(0.4, 1.8), Vector2(3.4, 5.4), Vector2(5.5, 5.3)],
]
var _spaces: Array[Rect2] = []
var _boxes: Array[Rect2] = []
var _rounds: Array[Vector3] = [] # x, z, radius
var _lanes: Array[PackedVector2Array] = []


## The square, the bridge, the roads and three workshops, or the terrace.
func lay(terrace: bool, amount: int) -> bool:
	min_x = 33.6 if terrace else -60.0
	min_z = -81.6 if terrace else -36.0
	cols = 288 if terrace else 1200
	rows = 264 if terrace else 864
	cell_count = cols * rows
	open_min_z = min_z
	total = amount
	seed_value = Plan.Identity.field_seed(STAGE, 0) + (Plan.Identity.LAP_STEP if terrace else 0)
	encore = 2
	towers = true
	fringe_recipe = MAP_FRINGE
	floor_area = Plan.Surface.new()
	floor_area.floor_bounds = Rect2(min_x, min_z, cols * PITCH, rows * PITCH)
	_survey(terrace)
	first.resize(cell_count + 1)
	remaining.resize(cell_count)
	_candidates.resize(cell_count)
	_weigh_floor(Vector2.ZERO)
	var sum := 0.0
	for w in _weight:
		sum += w
	if sum <= 0.0:
		return false
	var acc := 0.0
	var tallest := 0
	var before := 0
	var share := total / sum
	for c in cell_count:
		if _weight[c] > 0.0:
			acc += _weight[c]
			var next := mini(total, roundi(acc * share))
			remaining[c] = next - before
			tallest = maxi(tallest, next - before)
			before = next
		first[c + 1] = before
	if before != total or tallest > 65535:
		return false
	rise = CREST / tallest
	live_count = total
	return true


## Takes an even share off every pile: what an earlier visit already cleaned.
func thin(pieces: int) -> void:
	var gone := clampi(pieces, 0, live_count)
	if gone == 0:
		return
	if gone == live_count:
		remaining.fill(0)
		live_count = 0
		return
	var keep := live_count - gone
	var share := float(keep) / live_count
	var acc := 0.0
	var before := 0
	for c in cell_count:
		if remaining[c]:
			acc += remaining[c] * share
			var next := mini(keep, roundi(acc))
			var left := mini(remaining[c], next - before)
			before += left
			remaining[c] = left
	live_count = before


func _wall(from: Vector2, to: Vector2, height := 9.0) -> void:
	var size := to - from
	floor_area.add_box(from + size * 0.5, size, height, 0.02, false)


func _survey(terrace: bool) -> void:
	if not terrace:
		for area: Rect2 in YARD:
			_spaces.append(area)
		for spot: Vector3 in [Layout.SERVICE, Layout.STAND]:
			var half := Vector2(2.3, 1.2)
			_boxes.append(Rect2(Vector2(spot.x, spot.z) - half, half * 2))
			_wall(Vector2(spot.x, spot.z) - half, Vector2(spot.x, spot.z) + half, 3.0)
			_rounds.append(Vector3(spot.x, spot.z + 2.2, 1.0))
		_rounds.append(Vector3(Layout.SQUARE.x, Layout.SQUARE.z, 2.3))
		_rounds.append(Vector3(Layout.ARRIVAL.x, Layout.ARRIVAL.z, 0.9))
		_rounds.append(Vector3(Layout.PARKING.x, Layout.PARKING.z, 3.8))
		_lanes.append(PackedVector2Array([Vector2(0, 50), Vector2(0, 17.0), Vector2(-3.2, 14.6), Vector2(-54, 14.8)]))
		_lanes.append(PackedVector2Array([Vector2(0, 17.0), Vector2(3.2, 14.6), Vector2(54, 14.8)]))
	for i in Layout.SITES.size():
		if (Layout.SITES[i].y > 0.0) != terrace:
			if i == 3:
				# The long way up starts in the yard. The ramp stays clear, like every stair.
				_spaces.append(Rect2(48.0 - 3.05, -9.0, 6.1, 20.5))
				_lanes.append(PackedVector2Array([Vector2(48, 12), Vector2(48, -10)]))
			continue
		var at := Vector2(Layout.SITES[i].x, Layout.SITES[i].z)
		_spaces.append(Rect2(at - ROOM, ROOM * 2))
		var south := -55.2 if terrace else 12.0
		_spaces.append(Rect2(at.x - 3.05, at.y + 5.5, 6.1, south - at.y - 5.5))
		var press := _flat(Mill.PRESSES[i])
		var trunk := _flat(Mill.TRUNKS[i])
		var core := _flat(Mill.CORES[i])
		_boxes.append(Rect2(at + press - Vector2(3.9, 1.65), Vector2(7.8, 3.3)))
		_rounds.append(Vector3(at.x + trunk.x, at.y + trunk.y, 1.5))
		_rounds.append(Vector3(at.x + core.x, at.y + core.y, 1.7)) # And the place to work it.
		_rounds.append(Vector3(at.x + core.x, at.y + core.y + 2.7, 1.1))
		var way := PackedVector2Array([Vector2(at.x, south), at + Vector2(0, 5)])
		for step: Vector2 in ROUTES[i]:
			way.append(at + step)
		_lanes.append(way)
		var half := Vector2(12, 9)
		_wall(at - half, at + Vector2(12, -8.5))
		for side: float in [-1.0, 1.0]:
			var x := at.x + side * 11.75
			_wall(Vector2(x - 0.25, at.y - 9), Vector2(x + 0.25, at.y + 9))
			var near := at.x + side * 3.7
			var far := at.x + side * 12.0
			_wall(Vector2(minf(near, far), at.y + 8.5), Vector2(maxf(near, far), at.y + 9.0))


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# Reads only the plan above. Safe on any thread.
func _weigh_band(band: int, _key_site: Vector2) -> void:
	var from := band * BAND_ROWS * cols
	var end := mini(from + BAND_ROWS * cols, cell_count)
	var spots := PackedVector2Array()
	var weights := PackedFloat32Array()
	spots.resize(end - from)
	weights.resize(end - from)
	for left in range(0, cols, PATCH):
		var area := Rect2(cell_center(from + left), Vector2(PATCH, BAND_ROWS) * PITCH).grow(0.1)
		var spaces: Array[Rect2] = []
		for space in _spaces:
			if area.intersects(space):
				spaces.append(space)
		var close := area.grow(TILE_REACH)
		var boxes: Array[Rect2] = []
		var rounds: Array[Vector3] = []
		var segments := PackedVector2Array()
		var drifts: Array[Array] = []
		if not spaces.is_empty():
			for box in _boxes:
				if close.intersects(box):
					boxes.append(box)
			for ring in _rounds:
				if close.grow(ring.z).has_point(Vector2(ring.x, ring.y)):
					rounds.append(ring)
			# A lane farther than its edge plus its sway cannot lower this
			# patch. Keep both endpoints, even when the segment is axis-aligned.
			var reach := area.grow(LANE_EDGE + LANE_SWAY)
			for line in _lanes:
				for i in line.size() - 1:
					if reach.intersects(Rect2(line[i], Vector2.ZERO).expand(line[i + 1]), true):
						segments.append(line[i])
						segments.append(line[i + 1])
			for drift: Array in DRIFTS:
				if area.grow(drift[2]).has_point(Vector2(drift[0], drift[1])):
					drifts.append(drift)
		for row in range(from, end, cols):
			for c in range(row + left, mini(row + left + PATCH, row + cols)):
				var p := Vector2(min_x + (c % cols + 0.5) * PITCH, min_z + (c / cols + 0.5) * PITCH)
				spots[c - from] = p
				if not spaces.is_empty():
					weights[c - from] = _relief(p, spaces, boxes, rounds, segments, drifts)
	_bands[band] = [spots, weights]

const TILE_REACH := 2.4


func _relief(p: Vector2, spaces: Array[Rect2], boxes: Array[Rect2], rounds: Array[Vector3],
		segments: PackedVector2Array, drifts: Array[Array]) -> float:
	var edge := 0.0
	for space in spaces:
		var inside := space.size * 0.5 - (p - space.get_center()).abs()
		edge = maxf(edge, minf(inside.x, inside.y))
	for box in boxes:
		var off := (p - box.get_center()).abs() - box.size * 0.5
		edge = minf(edge, maxf(off.x, off.y))
	for ring in rounds:
		edge = minf(edge, p.distance_to(Vector2(ring.x, ring.y)) - ring.z)
	# A torn edge, like the one along the walls of a hall.
	var torn := 0.16 + 0.10 * sin(5.3 * p.x + 2.1 * p.y) + 0.06 * sin(11.7 * p.y - 7.9 * p.x)
	if edge <= torn:
		return 0.0
	var nearest_sq := INF
	for i in range(0, segments.size(), 2):
		var foot := Geometry2D.get_closest_point_to_segment(p, segments[i], segments[i + 1])
		nearest_sq = minf(nearest_sq, p.distance_squared_to(foot))
	var way := sqrt(nearest_sq) + LANE_SWAY * sin(0.9 * p.x + 0.8 * p.y)
	var rim := smoothstep(0.1, 1.7, edge)
	var aside := smoothstep(0.7, LANE_EDGE, way)
	var roll := 0.62 + 0.20 * sin(0.63 * p.x + 0.44 * p.y + 0.7 * sin(1.3 * p.y)) + 0.10 * cos(1.06 * p.y - 0.43 * p.x) + 0.05 * sin(2.7 * p.x + 1.7 * p.y)
	var h := (0.10 + 0.55 * aside) * roll
	for drift in drifts:
		var d := p.distance_to(Vector2(drift[0], drift[1])) / float(drift[2])
		if d < 1.0:
			h = maxf(h, float(drift[3]) * (1.0 - d * d) * (0.95 + 0.05 * sin(3.1 * p.x + 2.3 * p.y)) * lerpf(0.25, 1.0, aside))
	return 0.022 + h * rim
