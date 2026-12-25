extends Node3D
## Draws a PackedPile as one MultiMesh per 2 × 2 m chunk, straight from the pile's packed arrays.
##
## Layout ALL_LIVE, the default, instances every live piece, so every piece that can be seen is
## drawn. Layout SHELL also skips pieces whose slot center is more than `shell_meters` from the
## nearest open-air slot. One-to-one paper at this density is porous: offline ID renders still
## found visible pieces about 1 m in from the air, so SHELL is a measured option. It is not a proof
## of occlusion. A cut that brings air closer instances the pieces around it in the same rebuild.
## Neither layout samples, caps or thins pieces near the air. Each dirty chunk is rebuilt
## with one buffer submission when it contains live pieces.

const Pile = preload("res://game/buried/packed_pile.gd")
const PAPER_SHADER = preload("res://game/buried/packed_paper.gdshader")
const PAPER_ATLAS = preload("res://assets/art/confetti-pieces.png")

enum Layout { SHELL, ALL_LIVE }
## Piece size and look. LEGACY is the staged default: 0.24–0.40 m sheets with the linearized palette.
## BANK and FLOOR take each piece's size, silhouette and palette from game/paper_view.gd, the floor
## scraps' source: BANK uses its banked-paper size (the fan pile and relic bank, × 1.68) and FLOOR
## its loose-floor size. Both are opt-in, because one piece per 0.25 × 0.25 × 0.07 m slot leaves the
## smaller paper visibly porous over the unchanged collision columns. See docs/packed-pile.md.
enum PaperScale { LEGACY, BANK, FLOOR }

const CHUNK_CELLS := 8
const STRIDE := 16
const ORIGIN_Y := 7
const CUSTOM_X := 12
const CUSTOM_Y := 13
const COVER := 15
# Compatibility stores custom channels as binary16. Bias both integers into its exact range.
const CUSTOM_BIAS := 2048
const ID_LOW_BITS := 12
const SHAPE_COUNT := 6
# The original confetti palette from game/paper_view.gd.
const COLORS: Array[Color] = [Color("#ff526a"), Color("#ffe373"), Color("#4cf2cb"),
	Color("#ff83d5"), Color("#98eb76"), Color("#79adff"), Color("#ff984b")]
const PALETTE_COUNT := 7
const STYLE_COUNT := SHAPE_COUNT * PALETTE_COUNT
const ATLAS_REGIONS: Array[Rect2i] = [Rect2i(82, 265, 484, 172), Rect2i(744, 160, 372, 357),
	Rect2i(112, 731, 411, 420), Rect2i(665, 784, 525, 308), Rect2i(808, 216, 248, 248), Rect2i(808, 216, 248, 248)]
const NORMAL_RIM := 16
const LOW_RIM := 8
const PIECE_RADIUS := Vector2(0.14, 0.20)
const TILT := Vector2(0.06, 0.85)
# Mirrors paper_view.gd: base size 0.082 + k * 0.0054 m (k = 0..10), strips and cards × 1.24,
# banked paper × 1.68, Low × 1.12. The basis holds half the floor quad, so outline units are L / 2.
const FLOOR_BASE := 0.082
const FLOOR_STEP := 0.0054
const FLOOR_STEPS := 11
const FLOOR_LONG_SHAPES := 1.24
const BANK_SCALE := 1.68
const LOW_SCALE := 1.12

var layout := Layout.ALL_LIVE
## Set before setup(). Changes only the drawn size, silhouette set and palette encoding.
var paper_scale := PaperScale.LEGACY
var shell_meters := 1.0
var low := false
## Tests keep each chunk's last uploaded buffer to audit exactly what reached the renderer.
var keep_uploads := false
var stats := {"rebuilds": 0, "uploaded_bytes": 0, "allocations": 0, "refresh_usec": 0}

var _pile: Pile
var _chunks := Vector2i.ZERO
var _multimeshes: Array[RID] = []
var _instances: Array[RID] = []
var _capacity := PackedInt32Array()
var _counts := PackedInt32Array()
var _dirty := PackedByteArray()
var _dirty_list := PackedInt32Array()
var _uploads: Array[PackedFloat32Array] = []
var _pose := PackedFloat32Array()
# SHELL: the lowest drawn layer per column, and each window offset's layer allowance.
var _floor := PackedByteArray()
var _window: Array[Vector3i] = []
var _mesh: ArrayMesh
var _material := ShaderMaterial.new()

func setup(pile: Pile, scenario: RID, view_layout := Layout.ALL_LIVE, low_graphics := false) -> void:
	assert(_pile == null)
	_pile = pile
	layout = view_layout
	low = low_graphics
	_material.shader = PAPER_SHADER
	var palette := PackedVector4Array()
	for color in COLORS:
		# The floor scraps pass the palette to their shader unconverted. The matched profiles do the same.
		var value := color if paper_scale != PaperScale.LEGACY else color.srgb_to_linear()
		palette.append(Vector4(value.r, value.g, value.b, 1.0))
	_material.set_shader_parameter("palette", palette)
	_material.set_shader_parameter("floor_silhouettes", paper_scale != PaperScale.LEGACY)
	_material.set_shader_parameter("paper_atlas", PAPER_ATLAS)
	var atlas_size := Vector2(PAPER_ATLAS.get_size())
	var regions := PackedVector4Array()
	for region in ATLAS_REGIONS:
		regions.append(Vector4(region.position.x / atlas_size.x, region.position.y / atlas_size.y,
			region.size.x / atlas_size.x, region.size.y / atlas_size.y))
	_material.set_shader_parameter("atlas_regions", regions)
	_material.set_shader_parameter("use_atlas", not low)
	_mesh = piece_mesh(LOW_RIM if low else NORMAL_RIM)
	_mesh.surface_set_material(0, _material)
	_chunks = Vector2i(ceili(float(Pile.GRID.x) / CHUNK_CELLS), ceili(float(Pile.GRID.y) / CHUNK_CELLS))
	var total := _chunks.x * _chunks.y
	_capacity.resize(total)
	_counts.resize(total)
	_dirty.resize(total)
	_uploads.resize(total)
	_build_poses()
	_build_floor()
	for chunk in total:
		var multimesh := RenderingServer.multimesh_create()
		RenderingServer.multimesh_set_mesh(multimesh, _mesh.get_rid())
		var instance := RenderingServer.instance_create2(multimesh, scenario)
		RenderingServer.instance_geometry_set_cast_shadows_setting(instance,
			RenderingServer.SHADOW_CASTING_SETTING_OFF if low else RenderingServer.SHADOW_CASTING_SETTING_ON)
		_multimeshes.append(multimesh)
		_instances.append(instance)
		_mark(chunk)
	pile.pieces_taken.connect(_on_taken)
	flush()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for instance in _instances:
			RenderingServer.free_rid(instance)
		for multimesh in _multimeshes:
			RenderingServer.free_rid(multimesh)

func _process(_delta: float) -> void:
	flush()

## Rebuilds every dirty chunk. A pickup dirties at most four chunks, so the whole set is applied
## in the frame that removed the pieces. No taken piece lingers and no newly opened face waits.
func flush() -> int:
	var rebuilt := _dirty_list.size()
	for chunk in _dirty_list:
		_dirty[chunk] = 0
		_rebuild(chunk)
	_dirty_list.clear()
	return rebuilt

func pending() -> int:
	return _dirty_list.size()

## Refresh the recipe poses at both ends of an ALL_LIVE relocation. Keep recipe layers in
## the cache so compacted columns still get the correct resting and pickup poses.
func refresh_recipe_cells(cells: PackedInt32Array) -> int:
	assert(layout == Layout.ALL_LIVE)
	var started := Time.get_ticks_usec()
	var recipe_ids := _pile.recipe_slots()
	for cell in cells:
		_build_column_poses(cell, _pile.initial_depth(cell), _pile.first_id(cell), recipe_ids)
		_mark(chunk_of_cell(cell))
	var rebuilt := flush()
	# CPU span of the relocation refresh, read by the opt-in native benchmark.
	stats.refresh_usec = Time.get_ticks_usec() - started
	return rebuilt

func chunk_count() -> int:
	return _multimeshes.size()

func occupied_chunks() -> int:
	var occupied := 0
	for count in _counts:
		occupied += int(count > 0)
	return occupied

func instanced_count() -> int:
	var total := 0
	for count in _counts:
		total += count
	return total

func mesh_vertices() -> int:
	return (LOW_RIM if low else NORMAL_RIM) + 1

func mesh_triangles() -> int:
	return LOW_RIM if low else NORMAL_RIM

func gpu_instance_bytes() -> int:
	var total := 0
	for capacity in _capacity:
		total += capacity * STRIDE * 4
	return total

func pose_cache_bytes() -> int:
	return _pose.size() * 4

## Occupied chunks whose bounds touch the frustum, and the instances they submit.
func frustum_load(planes: Array[Plane]) -> Vector2i:
	var chunks := 0
	var pieces := 0
	for chunk in _counts.size():
		if _counts[chunk] == 0:
			continue
		var bounds := chunk_bounds(chunk)
		var inside := true
		for plane in planes:
			var far_corner := Vector3(
				bounds.end.x if plane.normal.x < 0.0 else bounds.position.x,
				bounds.end.y if plane.normal.y < 0.0 else bounds.position.y,
				bounds.end.z if plane.normal.z < 0.0 else bounds.position.z)
			# Godot's camera planes point outward. A box is outside when its innermost corner is in front.
			if plane.distance_to(far_corner) > 0.0:
				inside = false
				break
		if inside:
			chunks += 1
			pieces += _counts[chunk]
	return Vector2i(chunks, pieces)

func chunk_bounds(chunk: int) -> AABB:
	var coord := Vector2i(chunk % _chunks.x, chunk / _chunks.x) * CHUNK_CELLS
	var margin := PIECE_RADIUS.y + 0.02
	var start := Pile.ROOM_ORIGIN + Vector3(coord.x * Pile.CELL_SIZE - margin, -margin, coord.y * Pile.CELL_SIZE - margin)
	var size := Vector3(CHUNK_CELLS * Pile.CELL_SIZE + 2.0 * margin, Pile.MAX_HEIGHT + 2.0 * margin,
		CHUNK_CELLS * Pile.CELL_SIZE + 2.0 * margin)
	return AABB(start, size)

## Every live ID present in the most recent uploads, for audits. Needs `keep_uploads`.
func uploaded_ids() -> PackedInt32Array:
	var ids := PackedInt32Array()
	for chunk in _uploads.size():
		var data := _uploads[chunk]
		for slot in _counts[chunk]:
			var at := slot * STRIDE
			var upper := int(data[at + CUSTOM_Y]) + CUSTOM_BIAS
			ids.append(_decode_id(int(data[at + CUSTOM_X]), upper / STYLE_COUNT))
	return ids

func uploaded_record(chunk: int, slot: int) -> PackedFloat32Array:
	var record := _uploads[chunk].slice(slot * STRIDE, (slot + 1) * STRIDE)
	decode_upload_records(record)
	return record

func uploaded_count(chunk: int) -> int:
	return _counts[chunk]

## Logical audit records for offline renders: full ID, shape * 8 + palette, fold, cover.
func uploaded_records() -> PackedFloat32Array:
	var records := PackedFloat32Array()
	for chunk in _uploads.size():
		records.append_array(_uploads[chunk].slice(0, _counts[chunk] * STRIDE))
	decode_upload_records(records)
	return records

func flight_mesh() -> ArrayMesh:
	return _mesh

## Capture the resting art and settled pose before a pulse changes the column.
func flight_art(hit: Pile.Hit) -> Dictionary:
	var at := hit.id * STRIDE
	var basis := Basis(Vector3(_pose[at], _pose[at + 4], _pose[at + 8]),
		Vector3(_pose[at + 1], _pose[at + 5], _pose[at + 9]),
		Vector3(_pose[at + 2], _pose[at + 6], _pose[at + 10]))
	var initial_layer := _pile.recipe_layer(hit.id, hit.cell)
	var origin := Vector3(_pose[at + 3], _pose[at + 7] + (hit.layer - initial_layer) * Pile.LAYER_HEIGHT, _pose[at + 11])
	return {"basis": basis, "origin": origin, "art": Color(_pose[at + CUSTOM_X],
		_pose[at + CUSTOM_Y], _pose[at + 14], 0.0)}

## Converts a copy of the visible renderer records to the logical audit format in place.
static func decode_upload_records(records: PackedFloat32Array) -> void:
	for at in range(0, records.size(), STRIDE):
		var upper := int(records[at + CUSTOM_Y]) + CUSTOM_BIAS
		var style := upper % STYLE_COUNT
		records[at + CUSTOM_X] = _decode_id(int(records[at + CUSTOM_X]), upper / STYLE_COUNT)
		records[at + CUSTOM_Y] = (style / PALETTE_COUNT) * 8 + style % PALETTE_COUNT

static func _decode_id(low_channel: int, high_id: int) -> int:
	return (high_id << ID_LOW_BITS) + low_channel + CUSTOM_BIAS

static func _encode_custom(id: int, shape: int, color: int) -> Vector2i:
	var low_id := id & ((1 << ID_LOW_BITS) - 1)
	var upper := (id >> ID_LOW_BITS) * STYLE_COUNT + shape * PALETTE_COUNT + color
	return Vector2i(low_id - CUSTOM_BIAS, upper - CUSTOM_BIAS)

func chunk_of_cell(cell: int) -> int:
	var coord := _pile.cell_coord(cell) / CHUNK_CELLS
	return coord.y * _chunks.x + coord.x

## The first instanced layer of a column.
func first_drawn_layer(cell: int) -> int:
	return 0 if layout == Layout.ALL_LIVE else _floor[cell]

func _on_taken(_ids: PackedInt32Array, cells: PackedInt32Array) -> void:
	for cell in cells:
		_mark(chunk_of_cell(cell))
		if layout == Layout.ALL_LIVE:
			continue
		# A lower column brings open air closer to the columns around it.
		var coord := _pile.cell_coord(cell)
		var live := _pile.depth(cell)
		for offset in _window:
			var neighbor := _pile.cell_index(coord + Vector2i(offset.x, offset.y))
			if neighbor >= 0 and live - offset.z < _floor[neighbor]:
				_floor[neighbor] = maxi(0, live - offset.z)
				_mark(chunk_of_cell(neighbor))

func _mark(chunk: int) -> void:
	if _dirty[chunk] == 0:
		_dirty[chunk] = 1
		_dirty_list.append(chunk)

func _rebuild(chunk: int) -> void:
	var depths := _pile.live_depths()
	var initial := _pile.initial_depths()
	var offsets := _pile.offsets()
	var slots := _pile.slots()
	var recipe_ids := _pile.recipe_slots()
	var data := PackedFloat32Array()
	var count := 0
	var first := Vector2i(chunk % _chunks.x, chunk / _chunks.x) * CHUNK_CELLS
	for z in range(first.y, mini(first.y + CHUNK_CELLS, Pile.GRID.y)):
		var row := z * Pile.GRID.x
		for x in range(first.x, mini(first.x + CHUNK_CELLS, Pile.GRID.x)):
			var cell := row + x
			var live := depths[cell]
			if live == 0:
				continue
			var lowest := first_drawn_layer(cell)
			var base := offsets[cell]
			if live == initial[cell] and recipe_ids.is_empty():
				# An untouched column still holds its contiguous IDs at their recipe layers.
				data.append_array(_pose.slice((base + lowest) * STRIDE, (base + live) * STRIDE))
			else:
				for layer in range(lowest, live):
					var id := slots[base + layer]
					var at := data.size()
					data.append_array(_pose.slice(id * STRIDE, (id + 1) * STRIDE))
					var recipe_layer := id - base if recipe_ids.is_empty() else _pile.recipe_layer(id, cell)
					data[at + ORIGIN_Y] -= (recipe_layer - layer) * Pile.LAYER_HEIGHT
					data[at + COVER] = live - 1 - layer
			count += live - lowest
	var multimesh := _multimeshes[chunk]
	if count > _capacity[chunk]:
		_capacity[chunk] = count + (count >> 2) + 32
		RenderingServer.multimesh_allocate_data(multimesh, _capacity[chunk], RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
		RenderingServer.multimesh_set_custom_aabb(multimesh, chunk_bounds(chunk))
		stats.allocations += 1
	_counts[chunk] = count
	if count == 0:
		if _capacity[chunk] > 0:
			RenderingServer.multimesh_set_visible_instances(multimesh, 0)
		_uploads[chunk] = PackedFloat32Array()
		return
	data.resize(_capacity[chunk] * STRIDE)
	RenderingServer.multimesh_set_buffer(multimesh, data)
	RenderingServer.multimesh_set_visible_instances(multimesh, count)
	stats.rebuilds += 1
	stats.uploaded_bytes += data.size() * 4
	if keep_uploads:
		_uploads[chunk] = data

## SHELL draws layer l of column c when some column n within `shell_meters` horizontally has open
## air at or above l - k, where k is the vertical allowance left after the horizontal distance.
func _build_floor() -> void:
	_window.clear()
	var reach := floori(shell_meters / Pile.CELL_SIZE)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var flat := Vector2(dx, dz).length() * Pile.CELL_SIZE
			if flat <= shell_meters + 0.0001:
				_window.append(Vector3i(dx, dz, floori(sqrt(maxf(0.0, shell_meters * shell_meters - flat * flat)) / Pile.LAYER_HEIGHT + 0.0001)))
	var cells := _pile.cell_count()
	_floor.resize(cells)
	_floor.fill(0)
	if layout == Layout.ALL_LIVE:
		return
	for cell in cells:
		var live := _pile.depth(cell)
		if live == 0:
			continue
		var coord := _pile.cell_coord(cell)
		var lowest := live
		for offset in _window:
			lowest = mini(lowest, _pile.depth_at(coord + Vector2i(offset.x, offset.y)) - offset.z)
		_floor[cell] = maxi(0, lowest)

## One 16-float instance record per pile ID at its recipe layer: transform rows, then custom data.
func _build_poses() -> void:
	var count := _pile.initial_count
	_pose.resize(count * STRIDE)
	var initial := _pile.initial_depths()
	var offsets := _pile.offsets()
	var recipe_ids := _pile.recipe_slots()
	for cell in initial.size():
		if initial[cell] != 0:
			_build_column_poses(cell, initial[cell], offsets[cell], recipe_ids)

func _build_column_poses(cell: int, layers: int, base: int, recipe_ids: PackedInt32Array) -> void:
	var corner := _pile.cell_corner(cell)
	for layer in layers:
		var slot := base + layer
		var id := recipe_ids[slot] if not recipe_ids.is_empty() else slot
		var h := _hash(id ^ (_pile.seed_value * 0x45d9f3b))
		var g := _hash(h)
		var u := float(h & 0xffff) / 65535.0
		var v := float((h >> 16) & 0xffff) / 65535.0
		var w := float(g & 0xffff) / 65535.0
		var t := float((g >> 16) & 0xffff) / 65535.0
		var shape := (h >> 24) % SHAPE_COUNT
		var radius := lerpf(PIECE_RADIUS.x, PIECE_RADIUS.y, w) if paper_scale == PaperScale.LEGACY \
			else matched_half_size(shape, w, paper_scale, low)
		var axis := Vector3(cos(v * TAU), 0.0, sin(v * TAU))
		var tilt := lerpf(TILT.x, TILT.y, pow(t, 1.8))
		var basis := (Basis(axis, tilt) * Basis(Vector3.UP, u * TAU)).scaled(Vector3.ONE * radius)
		var position := corner + Vector3(
			Pile.CELL_SIZE * (0.5 + (float((g >> 3) & 255) / 255.0 - 0.5) * 0.7),
			(layer + 0.5) * Pile.LAYER_HEIGHT + (float((h >> 5) & 63) / 63.0 - 0.5) * 0.02,
			Pile.CELL_SIZE * (0.5 + (float((g >> 11) & 255) / 255.0 - 0.5) * 0.7))
		var color := ((g >> 20) ^ (id * 73)) % PALETTE_COUNT
		var custom := _encode_custom(id, shape, color)
		var fold := (float((g >> 26) & 31) / 31.0) * 0.55 * (1.0 if (h & 0x40000) == 0 else -1.0)
		var at := id * STRIDE
		_pose[at] = basis.x.x
		_pose[at + 1] = basis.y.x
		_pose[at + 2] = basis.z.x
		_pose[at + 3] = position.x
		_pose[at + 4] = basis.x.y
		_pose[at + 5] = basis.y.y
		_pose[at + 6] = basis.z.y
		_pose[at + 7] = position.y
		_pose[at + 8] = basis.x.z
		_pose[at + 9] = basis.y.z
		_pose[at + 10] = basis.z.z
		_pose[at + 11] = position.z
		_pose[at + CUSTOM_X] = custom.x
		_pose[at + CUSTOM_Y] = custom.y
		_pose[at + 14] = fold
		_pose[at + 15] = layers - 1 - layer

## Half the floor quad's long side for one piece, from the same uniform draw as the legacy radius.
static func matched_half_size(shape: int, draw: float, scale: int, low_graphics: bool) -> float:
	var size := FLOOR_BASE + float(mini(floori(draw * FLOOR_STEPS), FLOOR_STEPS - 1)) * FLOOR_STEP
	if shape == 0 or shape == 3:
		size *= FLOOR_LONG_SHAPES
	if scale == PaperScale.BANK:
		size *= BANK_SCALE
	if low_graphics:
		size *= LOW_SCALE
	return size * 0.5

static func _hash(value: int) -> int:
	var x := value & 0xffffffff
	x = ((x ^ (x >> 16)) * 0x7feb352d) & 0xffffffff
	x = ((x ^ (x >> 15)) * 0x846ca68b) & 0xffffffff
	return x ^ (x >> 16)

## A fan polygon: one center vertex and a rim on the unit square's perimeter. The shader bends the
## rim into each silhouette and folds it along the local Z axis.
static func piece_mesh(rim: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece_arrays(rim))
	mesh.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	return mesh

static func piece_arrays(rim: int) -> Array:
	var points := PackedVector3Array([Vector3.ZERO])
	var per_side := rim / 4
	var corners := [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
	for side in 4:
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % 4]
		for step in per_side:
			var q := from.lerp(to, float(step) / per_side)
			points.append(Vector3(q.x, 0.0, q.y))
	var indices := PackedInt32Array()
	for index in rim:
		indices.append_array([0, 1 + (index + 1) % rim, 1 + index])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
