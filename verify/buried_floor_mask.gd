extends RefCounted
## Immutable scoring domain. The player clearance grid and live-paper heights are separate.

var origin_mm: Vector2i
var grid: Vector2i
var cell_mm: int
var scoring_rect: Rect2i

static func from_data(data: Dictionary, geometry: Dictionary) -> RefCounted:
	if data.get("version") != 1 or data.get("room") != "dance":
		return null
	if not integers(data.get("origin_xz_mm"), 2) or not integers(data.get("grid_xz"), 2) \
			or not integers(data.get("scoring_rect_indices_xz"), 4):
		return null
	var mask := new()
	mask.origin_mm = pair(data.origin_xz_mm)
	mask.grid = pair(data.grid_xz)
	if data.get("cell_mm") != 250 or geometry.get("cell_size_m") != 0.25:
		return null
	mask.cell_mm = 250
	var edges: Array = data.scoring_rect_indices_xz
	var end := Vector2i(int(edges[2]), int(edges[3]))
	var begin := Vector2i(int(edges[0]), int(edges[1]))
	mask.scoring_rect = Rect2i(begin, end - begin)
	if not Rect2i(Vector2i.ZERO, mask.grid).encloses(mask.scoring_rect) or not mask.scoring_rect.has_area():
		return null
	var room_end: Vector2i = mask.origin_mm + mask.grid * mask.cell_mm
	var score_min: Vector2i = mask.origin_mm + begin * mask.cell_mm
	var score_max: Vector2i = mask.origin_mm + end * mask.cell_mm
	var scoring_grid: Variant = geometry.get("scoring_grid_xz")
	if _aabb_m(mask.origin_mm, room_end) != geometry.get("dance_floor_aabb_xz_m") \
			or _aabb_m(score_min, score_max) != geometry.get("scoring_aabb_xz_m") \
			or not integers(scoring_grid, 2) or mask.scoring_rect.size != pair(scoring_grid) \
			or mask.scoring_rect.get_area() != geometry.get("scoring_cell_count"):
		return null
	return mask

func score_index(room_cell: Vector2i) -> int:
	if not scoring_rect.has_point(room_cell):
		return -1
	var local := room_cell - scoring_rect.position
	return local.y * scoring_rect.size.x + local.x

func center_mm(room_cell: Vector2i) -> Vector2i:
	return origin_mm + room_cell * cell_mm + Vector2i.ONE * (cell_mm >> 1)

static func integers(value: Variant, count: int) -> bool:
	if not value is Array or value.size() != count:
		return false
	for item: Variant in value:
		if not (item is int or item is float) or not is_finite(float(item)) \
				or absf(float(item)) >= 2147483648.0 or float(item) != floorf(float(item)):
			return false
	return true

static func pair(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))

static func _aabb_m(begin: Vector2i, end: Vector2i) -> Array:
	return [begin.x / 1000.0, begin.y / 1000.0, end.x / 1000.0, end.y / 1000.0]
