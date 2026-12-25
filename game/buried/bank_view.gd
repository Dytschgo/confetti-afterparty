extends Node3D

const Field = preload("res://game/buried/volume_field.gd")

const NORMAL_CAP := 12000
const LOW_CAP := 6000
const REMESH_PER_FRAME := 2
const Paper = preload("res://game/buried/packed_pile_view.gd")
const BUNDLE_SHADER = preload("res://game/buried/bank_paper.gdshader")
const SCRAPS_PER_LAYER := 100
class Chunk:
	var cells: Array[Vector2i] = []
	var loose := MeshInstance3D.new()
	var owners := PackedInt32Array()
	var papers := MultiMesh.new()
	var samples := PackedInt32Array()

var _field: Field
var _chunks := {}
var _dirty := {}
var _sample_chunks := {}
var _loose_material := StandardMaterial3D.new()

func setup(field: Field, low := false) -> void:
	assert(_field == null)
	_field = field
	_loose_material.vertex_color_use_as_albedo = true
	_loose_material.roughness = 0.96
	for cell in field.cells():
		var key := field.chunk_at(cell)
		if not _chunks.has(key):
			_chunks[key] = Chunk.new()
		var chunk: Chunk = _chunks[key]
		chunk.cells.append(cell)
	var keys: Array = _chunks.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.y == b.y else a.y < b.y)
	var cap := LOW_CAP if low else NORMAL_CAP
	var fold := _bundle_mesh(low)
	for index in keys.size():
		var key: Vector2i = keys[index]
		var chunk: Chunk = _chunks[key]
		var pieces := 0
		for cell in chunk.cells:
			pieces += field.initial_depth(cell)
		# A fixed quota makes the total independent of the order chunks are rebuilt.
		@warning_ignore("integer_division")
		var quota := cap / keys.size() + int(index < cap % keys.size())
		chunk.loose.material_override = _loose_material
		chunk.loose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(chunk.loose)
		chunk.papers.mesh = fold
		chunk.papers.transform_format = MultiMesh.TRANSFORM_3D
		chunk.papers.use_custom_data = true
		chunk.papers.instance_count = mini(quota, pieces)
		chunk.papers.visible_instance_count = 0
		var paper_node := MultiMeshInstance3D.new()
		paper_node.multimesh = chunk.papers
		paper_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(paper_node)
		_dirty[key] = true
	field.column_changed.connect(_mark_changed)
	field.pieces_taken.connect(_hide_taken)

func _process(_delta: float) -> void:
	remesh_pending()

func remesh_pending() -> int:
	var rebuilt := 0
	while rebuilt < REMESH_PER_FRAME and not _dirty.is_empty():
		var key: Vector2i = _dirty.find_key(true)
		_dirty.erase(key)
		_rebuild(_chunks[key])
		rebuilt += 1
	return rebuilt

func sample_ids() -> PackedInt32Array:
	var result := PackedInt32Array()
	for chunk: Chunk in _chunks.values():
		result.append_array(chunk.samples)
	return result

func _mark_changed(cell: Vector2i) -> void:
	var key := _field.chunk_at(cell)
	_dirty[key] = true
	for normal: Vector3i in Field.SIDES:
		var neighbor := cell + Vector2i(normal.x, normal.z)
		var adjacent := _field.chunk_at(neighbor)
		if adjacent != key and _field.initial_depth(neighbor) > 0:
			_dirty[adjacent] = true

func _hide_taken(ids: PackedInt32Array) -> void:
	# A campaign ID may own multiple cell layers in the same two-by-two tile.
	# Delete the entire bundle now, before deferred neighbor remeshing.
	for id in ids:
		if not _sample_chunks.has(id):
			continue
		var chunk: Chunk = _sample_chunks[id]
		for slot in range(chunk.owners.size()-1,-1,-1):
			if chunk.owners[slot] != id:
				continue
			var last := chunk.owners.size()-1
			if slot != last:
				chunk.papers.set_instance_transform(slot,chunk.papers.get_instance_transform(last))
				chunk.papers.set_instance_custom_data(slot,chunk.papers.get_instance_custom_data(last))
				chunk.owners[slot] = chunk.owners[last]
			chunk.owners.resize(last)
		chunk.papers.visible_instance_count = chunk.owners.size()
		chunk.samples.remove_at(chunk.samples.find(id))
		_sample_chunks.erase(id)
		# Loose strips are a single batched surface. Hide until the next rebuild.
		chunk.loose.visible = false

func _rebuild(chunk: Chunk) -> void:
	for id in chunk.samples:
		_sample_chunks.erase(id)
	chunk.samples.clear()
	chunk.owners.clear()
	var loose := SurfaceTool.new()
	loose.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Give every occupied column its crown first, even at the Low quota.
	for cell in chunk.cells:
		var layers := _field.depth(cell)
		if layers == 0:
			continue
		_add_layer(chunk,cell,layers-1,layers)
		var center := _field.cell_corner(cell) + Vector3(Field.CELL_SIZE*0.5,_field.elevation(layers),Field.CELL_SIZE*0.5)
		_add_strip(loose,center,_field.id_at(cell,layers-1))
	chunk.loose.mesh = loose.commit() if chunk.owners.size() else null
	chunk.loose.visible = true
	for cell in chunk.cells:
		var layers := _field.depth(cell)
		if layers <= 1:
			continue
		var lowest := layers
		for side: Vector3i in Field.SIDES:
			lowest = mini(lowest,_field.depth(cell+Vector2i(side.x,side.z)))
		for layer in range(layers-2,lowest-1,-1):
			_add_layer(chunk,cell,layer,layers)
	chunk.papers.visible_instance_count = chunk.owners.size()

func _add_layer(chunk: Chunk, cell: Vector2i, layer: int, layers: int) -> void:
	var slot := chunk.owners.size()
	if slot >= chunk.papers.instance_count:
		return
	var id := _field.id_at(cell,layer)
	if not _field.is_live(id):
		return
	var y := _field.elevation(layer)
	var center := _field.cell_corner(cell) + Vector3(Field.CELL_SIZE*0.5,y,Field.CELL_SIZE*0.5)
	var key := Paper._hash(id ^ (cell.x*173 + cell.y*7901 + layer*49157))
	var light := 1.0 - minf(0.32,(layers-1-layer)*0.035)
	chunk.papers.set_instance_transform(slot,Transform3D(Basis.IDENTITY,center))
	chunk.papers.set_instance_custom_data(slot,Color((key&4095)-2048,((key>>12)&4095)-2048,
		_field.elevation(layer+1)-y,light))
	chunk.owners.append(id)
	if not _sample_chunks.has(id):
		chunk.samples.append(id)
		_sample_chunks[id] = chunk

func _add_strip(surface: SurfaceTool, center: Vector3, id: int) -> void:
	# Actual loose slips rest flat at the top contact plane. Their corners stay
	# inside their owner cell, preventing strays in a freshly cleared path.
	var spin := Basis(Vector3.UP, float(id%53)*TAU/53.0)
	var half_span := 0.5*(Paper.FLOOR_BASE+Paper.FLOOR_STEP*(id%Paper.FLOOR_STEPS))*Paper.FLOOR_LONG_SHAPES
	var u := spin.x*half_span*0.931
	var v := spin.z*half_span*0.287
	var corners := [center-u-v,center+u-v,center+u+v,center-u+v]
	for i in [0,1,2,0,2,3]:
		surface.set_normal(Vector3.UP)
		surface.set_color(Paper.COLORS[id%Paper.COLORS.size()])
		surface.add_vertex(corners[i])

func _bundle_mesh(low: bool) -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = BUNDLE_SHADER
	var palette := PackedVector4Array()
	for c in Paper.COLORS:
		palette.append(Vector4(c.r,c.g,c.b,1.0))
	var regions := PackedVector4Array()
	var size := Vector2(Paper.PAPER_ATLAS.get_size())
	for region in Paper.ATLAS_REGIONS:
		regions.append(Vector4(region.position.x/size.x,region.position.y/size.y,
			region.size.x/size.x,region.size.y/size.y))
	material.set_shader_parameter("palette",palette)
	material.set_shader_parameter("atlas_regions",regions)
	material.set_shader_parameter("paper_atlas",Paper.PAPER_ATLAS)
	material.set_shader_parameter("use_atlas",not low)
	var rim := Paper.NORMAL_RIM
	var base := Paper.piece_mesh(rim).surface_get_arrays(0)
	var positions := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in SCRAPS_PER_LAYER:
		for index: int in base[Mesh.ARRAY_INDEX]:
			indices.append(index + positions.size())
		positions.append_array(base[Mesh.ARRAY_VERTEX])
		for vertex in rim+1:
			uv.append(Vector2(i,0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	mesh.custom_aabb = AABB(Vector3(-0.24,-0.12,-0.24),Vector3(0.48,0.36,0.48))
	return mesh
