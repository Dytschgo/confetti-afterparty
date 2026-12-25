extends RefCounted
## Mount imported scenery at a gameplay pivot and temporarily remove
## attract-mode pieces that share the same physical playfield.

static func place(host: Node3D, scene: PackedScene, at := Vector3.ZERO, size := 1.0, yaw := 0.0, part := "") -> Node3D:
	var model := scene.instantiate() as Node3D
	if not part.is_empty():
		var mesh := model.find_child(part,true,false) as Node3D
		if mesh:
			mesh.get_parent().remove_child(mesh)
			mesh.owner = null
			model.free()
			model = mesh
	host.add_child(model)
	model.position = at
	model.scale = Vector3.ONE*size
	model.rotation.y = yaw
	if model is MeshInstance3D:
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in model.find_children("*","MeshInstance3D",true,false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model

static func mute_attract(view: Node3D, room: Node3D, names: Array[String]) -> void:
	for title in names:
		var prop := room.find_child(title,true,false) as Node3D
		if prop and prop.visible:
			prop.hide()
			view.tree_exiting.connect(func() -> void:
				if is_instance_valid(prop):
					prop.show()
			, CONNECT_ONE_SHOT)
