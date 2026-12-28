extends TextureRect
## A small stage of its own for one model, turning slowly on a clear ground.

var pivot: Node3D
var still := false
var _time := 0.0


## `fill` is how much of the picture's height the model takes.
func show_model(path: String, pixels: Vector2i, fill := 0.86, lean := -0.16) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	if DisplayServer.get_name() == "headless":
		return
	var view := SubViewport.new()
	view.size = pixels
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	# Refreshing the offers replaces the whole card. Draw its new texture on
	# the first frame, before the parent can sample an unrendered viewport.
	view.render_target_update_mode = SubViewport.UPDATE_ONCE if still else SubViewport.UPDATE_ALWAYS
	add_child(view)
	texture = view.get_texture()
	var camera := Camera3D.new()
	camera.fov = 24.0
	camera.position.z = 5.0
	var world := Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = Color.TRANSPARENT
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = Color("fff1dc")
	world.ambient_light_energy = 0.6
	# Metal needs something to mirror.
	var sky := Sky.new()
	var dome := ProceduralSkyMaterial.new()
	dome.sky_top_color = Color("fff3da")
	dome.sky_horizon_color = Color("c9803a")
	dome.ground_horizon_color = Color("5a2f1c")
	dome.ground_bottom_color = Color("0d1c22")
	sky.sky_material = dome
	world.sky = sky
	world.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	world.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	camera.environment = world
	view.add_child(camera)
	for lamp: Array in [[Vector3(-3, 4, 4), Color("ffefda"), 1.35], [Vector3(4, 1, 3), Color("ffc98a"), 0.5], [Vector3(1, 2, -4), Color("89fff2"), 1.6]]:
		var light := DirectionalLight3D.new()
		light.light_color = lamp[1]
		light.light_energy = lamp[2]
		view.add_child(light)
		light.look_at_from_position(lamp[0], Vector3.ZERO)
	pivot = Node3D.new()
	view.add_child(pivot)
	var model := (load(path) as PackedScene).instantiate() as Node3D
	pivot.add_child(model)
	var bounds := AABB()
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var box := node.global_transform * node.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	model.position -= bounds.get_center()
	var tall := 2.0 * 5.0 * tan(deg_to_rad(12.0)) * fill
	pivot.scale = Vector3.ONE * (tall / maxf(bounds.size.y, 0.001))
	pivot.rotation = Vector3(-lean, 0, 0)


func _process(delta: float) -> void:
	if not pivot or still or not is_visible_in_tree():
		return
	_time += delta
	# It swings from side to side: its good face never leaves.
	pivot.rotation.y = sin(_time * 0.9) * 0.62
