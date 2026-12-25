extends "res://game/buried/volume_field.gd"

const PaperField = preload("res://game/paper_field.gd")

# Recipe 1 is also the default when opening a pre-bank campaign save.
const RECIPE_VERSION := 1
const FLOOR_ORIGIN := Vector3(-5.25, 0.0, 1.5)
const TILES_WIDE := 8
const TILE_CELLS := 2
const BANDS := 4
const ID_COUNT := TILES_WIDE * TILES_WIDE * BANDS
const FOOTPRINT := Rect2(Vector2(FLOOR_ORIGIN.x, FLOOR_ORIGIN.z), Vector2.ONE * TILES_WIDE * TILE_CELLS * CELL_SIZE)
const CUT := Rect2i(6, 4, 4, 12)
const APPROACH := Vector2(-3.25, 6.35)
const ENTRY := Vector2(0.0, 7.9)
const STATION_APRON := Vector2(-7.05, 6.4)
const SERVICE_WAYPOINTS := [ENTRY, APPROACH, STATION_APRON, Vector2(0.0, 3.0)]

var _papers: PaperField
# These indexes can be regenerated from the recipe and original floor.
var _owners := PackedInt32Array()
var _owner_tiles := PackedInt32Array()
var _taking := false

@warning_ignore("integer_division")
func setup(papers: PaperField, seed_value: int, recipe_version := RECIPE_VERSION) -> bool:
	if _papers != null or recipe_version != RECIPE_VERSION or papers == null:
		return false
	if papers.points.size() != PaperField.DANCE or papers.alive.size() != PaperField.DANCE:
		return false
	if papers.pile_begin != PaperField.DANCE - PaperField.PILE or papers.alive.count(0) + papers.alive.count(1) != PaperField.DANCE:
		return false
	var ids := PackedInt32Array()
	var donors := PackedInt32Array()
	for id in papers.points.size():
		if FOOTPRINT.has_point(papers.points[id]):
			if not eligible_donor(papers, id):
				return false
			ids.append(id)
		elif eligible_donor(papers, id):
			donors.append(id)
	if ids.size() > ID_COUNT or ids.size() + donors.size() < ID_COUNT:
		return false
	for index in ID_COUNT - ids.size():
		ids.append(donors[index])
	ids.sort()

	var columns := {}
	for tile in TILES_WIDE * TILES_WIDE:
		var corner := _tile_corner(tile)
		var x := corner.x / TILE_CELLS
		var z := corner.y / TILE_CELLS
		var rim := mini(x, TILES_WIDE - 1 - x)
		var variation := posmod((seed_value % 97) + x * 19 + z * 23, 4)
		var layers := mini(20, 4 + rim * 4 + z + variation)
		for dz in TILE_CELLS:
			for dx in TILE_CELLS:
				columns[corner + Vector2i(dx, dz)] = layers
	_set_columns(columns, FLOOR_ORIGIN, MAX_HEIGHT)
	_papers = papers
	_owners = ids
	_owner_tiles.resize(papers.points.size())
	_owner_tiles.fill(-1)
	initial_count = ids.size()
	for index in ids.size():
		_owner_tiles[ids[index]] = index / BANDS
		live_count += papers.alive[ids[index]]
	for tile in TILES_WIDE * TILES_WIDE:
		_refresh_tile(tile)
	return true

static func eligible_donor(papers: PaperField, id: int) -> bool:
	return id >= PaperField.RUNWAY_PAPER and id < papers.remote_begin \
		and not papers.bank_papers.has(id) and not papers.in_lane(papers.points[id])

func owns(id: int) -> bool:
	return id >= 0 and id < _owner_tiles.size() and _owner_tiles[id] >= 0

func is_live(id: int) -> bool:
	return owns(id) and _papers.alive[id] == 1

@warning_ignore("integer_division")
func id_at(cell: Vector2i, layer: int) -> int:
	if layer < 0 or layer >= depth(cell):
		return -1
	var tile := (cell.y / TILE_CELLS) * TILES_WIDE + (cell.x / TILE_CELLS)
	var layers := initial_depth(cell)
	for band in BANDS:
		var id := _owners[tile * BANDS + band]
		if is_live(id):
			layer -= _band_depth(layers, band)
			if layer < 0:
				return id
	return -1

func exposed_ids(hits: Array[Hit], limit: int) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for hit in hits:
		if ids.size() >= limit:
			break
		if hit == null or not is_live(hit.id) or hit.id in ids:
			continue
		if id_at(hit.cell, hit.layer) == hit.id and exposed(hit.cell, hit.layer, hit.normal):
			ids.append(hit.id)
	return ids

## The synchronous ledger callback receives just the validated IDs. It updates the room mask,
## bag and pending cash together. This model reads that same mask to settle changed tiles.
func take_hits(hits: Array[Hit], limit: int, commit: Callable) -> PackedInt32Array:
	var accepted := PackedInt32Array()
	if _taking or not commit.is_valid():
		return accepted
	var offered := exposed_ids(hits, limit)
	if offered.is_empty():
		return accepted

	_taking = true
	commit.call(offered)
	var changed_tiles := {}
	for id in offered:
		if not is_live(id):
			accepted.append(id)
			changed_tiles[_owner_tiles[id]] = true
	live_count -= accepted.size()
	for tile: int in changed_tiles:
		_refresh_tile(tile)
	if not accepted.is_empty():
		pieces_taken.emit(accepted)
	for tile: int in changed_tiles:
		var corner := _tile_corner(tile)
		for dz in TILE_CELLS:
			for dx in TILE_CELLS:
				column_changed.emit(corner + Vector2i(dx, dz))
	_taking = false
	return accepted

func safe_position(point: Vector2, radius: float) -> Vector2:
	if can_stand_at(point, radius):
		return point
	var nearest := Vector2.INF
	var distance := INF
	for waypoint: Vector2 in SERVICE_WAYPOINTS:
		var gap := point.distance_squared_to(waypoint)
		if gap < distance and can_stand_at(waypoint, radius):
			distance = gap
			nearest = waypoint
	return nearest

func _refresh_tile(tile: int) -> void:
	var corner := _tile_corner(tile)
	var layers := initial_depth(corner)
	var remaining := 0
	for band in BANDS:
		if is_live(_owners[tile * BANDS + band]):
			remaining += _band_depth(layers, band)
	for dz in TILE_CELLS:
		for dx in TILE_CELLS:
			_live_depths[_index[corner + Vector2i(dx, dz)]] = remaining

@warning_ignore("integer_division")
func _band_depth(layers: int, band: int) -> int:
	return (layers * (band + 1)) / BANDS - (layers * band) / BANDS

@warning_ignore("integer_division")
func _tile_corner(tile: int) -> Vector2i:
	return Vector2i(tile % TILES_WIDE, tile / TILES_WIDE) * TILE_CELLS
