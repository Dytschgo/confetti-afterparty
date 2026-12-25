extends SceneTree
## Turntable and film strips of the duelist alone: --out=<dir>
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const CELL := Vector2i(400, 300)
func _initialize() -> void: _run.call_deferred()
func _shot(cam: Camera3D, from: Vector3, look: Vector3) -> Image:
	cam.look_at_from_position(from, look)
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.resize(CELL.x, CELL.y)
	return im
func _run() -> void:
	var out := ""
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_size(Vector2i(800, 600))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.23, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	var man := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.8
	man.mesh = cap
	man.position = Vector3(0, 0.9, 4.2)
	root.add_child(man)
	var cam := Camera3D.new()
	cam.fov = 50
	root.add_child(cam)
	cam.make_current()
	var rig := Rig.new()
	root.add_child(rig)
	for kind: String in ["rest", "stagger", "roar", "gather", "burst", "raise", "plant"] + Rig.MOVES.keys():
		if only and kind not in only.split(","): continue
		rig.position = Vector3.ZERO
		rig.rotation.y = 0
		rig.stop_move()
		rig.set_pose(&"idle" if kind == "rest" or Rig.MOVES.has(kind) else StringName(kind))
		for i in 60: rig.step(1.0 / 60.0)
		var views: Array[Image] = []
		if Rig.MOVES.has(kind):
			var keys: Array = Rig.MOVES[kind].keys
			rig.start_move(StringName(kind), 0.0, 1.0, 5.0)
			var stops: Array = keys.map(func(k: Array) -> float: return k[0])
			var t := 0.0
			for stop: float in stops:
				while t < stop:
					var m := rig.step_move(1.0 / 60.0)
					rig.position += rig.basis.z.normalized() * float(m.advance)
					rig.rotation.y += float(m.turn)
					rig.glide_velocity = Vector3(0, 0, float(m.advance) * 60.0)
					rig.step(1.0 / 60.0)
					t += 1.0 / 60.0
				views.append(await _shot(cam, Vector3(5.5, 3.2, 10.5), Vector3(0, 2.2, 1.5)))
		else:
			for spot: Vector3 in [Vector3(0, 2.4, 11), Vector3(8, 2.4, 7), Vector3(10, 2.4, 0), Vector3(-6, 2.4, -8)]:
				views.append(await _shot(cam, spot, Vector3(0, 2.5, 0)))
		var sheet := Image.create(CELL.x * 4, CELL.y * ceili(views.size() / 4.0), false, Image.FORMAT_RGB8)
		for i in views.size():
			sheet.blit_rect(views[i], Rect2i(Vector2i.ZERO, CELL), Vector2i(i % 4, i / 4) * CELL)
		sheet.save_png(out.path_join(kind + ".png"))
	quit()
