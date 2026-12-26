@tool
extends EditorScenePostImport
## Join surfaces within one moving part. Every finger still bends and flies
## away on its own. Nick keeps his textures and only joins the shadows.
const Paint = preload("res://game/factory/boss/rig_paint.gd")

func _post_import(scene: Node) -> Object:
	var source := get_source_file().get_file()
	var nick := source == "cleaner_avatar.glb"
	var dress := source in ["proprietor_body.glb", "proprietor_limbs.glb", "proprietor_hand_l.glb", "proprietor_hand_r.glb"]
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var model := part.mesh as ArrayMesh
		if not model or model.get_surface_count() < 2:
			continue
		part.set_meta(&"rig_shadow", _join(model, true, nick))
		if dress:
			part.mesh = _join(model, false)
			part.set_meta(&"rig_paint", true)
	return scene

func _join(model: ArrayMesh, shadow: bool, distance := true) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var slots := PackedVector2Array()
	var indices := PackedInt32Array()
	var sections: Array[PackedInt32Array] = []
	var changes := {}
	var coat := -1
	for i in model.get_surface_count():
		var name := model.surface_get_material(i).resource_name.get_slice(".", 0)
		# Only velvet gets an edge pass on Low. Keep it on its own.
		if not shadow and name == "PR_Coat":
			coat = i
			continue
		var arrays := model.surface_get_arrays(i)
		var first := points.size()
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		points.append_array(corners)
		if not shadow:
			var slot := Paint.NAMES.find(name)
			if slot < 0:
				push_error("Unknown rig paint " + name)
				return model
			normals.append_array(arrays[Mesh.ARRAY_NORMAL])
			var part := PackedVector2Array()
			part.resize(corners.size())
			part.fill(Vector2(slot, 0))
			slots.append_array(part)
		var order := _offset(arrays[Mesh.ARRAY_INDEX], first)
		indices.append_array(order)
		sections.append(order)
		# Keep the imported distance levels, with indices in the joined mesh.
		var lods := _levels(model, i) if distance else {}
		for edge: float in lods:
			if not changes.has(edge):
				changes[edge] = {}
			changes[edge][sections.size() - 1] = _offset(lods[edge], first)
	var levels := {}
	var edges := changes.keys()
	edges.sort()
	var last := indices.size()
	for edge: float in edges:
		for i: int in changes[edge]:
			sections[i] = changes[edge][i]
		var count := 0
		for section in sections:
			count += section.size()
		if count >= last or (shadow and count > last * 0.7):
			continue
		var level := PackedInt32Array()
		for section in sections:
			level.append_array(section)
		levels[edge] = level
		last = count
	var joined := ArrayMesh.new()
	joined.resource_name = model.resource_name
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_INDEX] = indices
	if not shadow:
		surface[Mesh.ARRAY_NORMAL] = normals
		surface[Mesh.ARRAY_TEX_UV] = slots
	joined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface, [], levels)
	if coat >= 0:
		joined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, model.surface_get_arrays(coat), [], _levels(model, coat))
		joined.surface_set_material(1, model.surface_get_material(coat))
	return joined

func _levels(model: ArrayMesh, i: int) -> Dictionary:
	var surface := RenderingServer.mesh_get_surface(model.get_rid(), i)
	var levels := {}
	for level: Dictionary in surface.get("lods", []):
		var data: PackedByteArray = level.index_data
		var small := PackedInt32Array()
		if surface.vertex_count <= 65536:
			small.resize(data.size() / 2)
			for k in small.size():
				small[k] = data.decode_u16(k * 2)
		else:
			small = data.to_int32_array()
		levels[level.edge_length] = small
	return levels

func _offset(indices: PackedInt32Array, by: int) -> PackedInt32Array:
	for i in indices.size():
		indices[i] += by
	return indices
