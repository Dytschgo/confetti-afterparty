extends SceneTree
## Real Grand Tour loop, fixed at 60 Hz. Godot receives only in-process test
## events, never desktop input. Run with --headless --audio-driver Dummy.
const Scene = preload("res://game/scale/grand_tour.tscn")
const Game = preload("res://game/scale/grand_tour.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const DT := 1.0/60.0
var checks := 0
var failures := 0
var game: Game
var save_dir := ""

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 10:
			printerr("FAIL ",label)

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save-dir="):
			save_dir = arg.trim_prefix("--save-dir=")
			if not Fixture.isolated_path(save_dir):
				quit(2)
				return
	run.call_deferred()

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func hold(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func turn(pixels: float) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(pixels,0)
	game._input(event)

func project(p: Vector3) -> Vector2:
	var local := game.eye.to_local(p)
	return Vector2(local.x,-local.y) * (360.0 / tan(deg_to_rad(game.eye.fov)*0.5) / -local.z)

func gather_surfaces(model: Node3D) -> Array:
	var surfaces := []
	for m: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if m.mesh == null or m == game.tool.airflow or game.tool.airflow.is_ancestor_of(m):
			continue
		for s in m.mesh.get_surface_count():
			var vertices: PackedVector3Array = m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var entry := [m,vertices]
			if m == game.tool.hose:
				var shapes := (m.mesh as ArrayMesh).surface_get_blend_shape_arrays(s)
				entry.append(shapes[0][Mesh.ARRAY_VERTEX])
				entry.append(shapes[1][Mesh.ARRAY_VERTEX])
			surfaces.append(entry)
	return surfaces

func clearance(surfaces: Array, mid: float, drawn: float) -> float:
	# Every vertex is on the same side of a separating plane through the
	# reticle. Retain a conservative margin even between triangle corners.
	var best := INF
	for entry: Array in surfaces:
		var node: Node3D = entry[0]
		var to_camera := game.eye.global_transform.affine_inverse()*node.global_transform
		var vertices: PackedVector3Array = entry[1]
		for i in vertices.size():
			var p := vertices[i]
			if entry.size() == 4:
				p = p*(1-mid-drawn)+entry[2][i]*mid+entry[3][i]*drawn
			var local := to_camera*p
			if local.z < 0.0:
				best = minf(best, -local.y / -local.z)
	return best * 360.0 / tan(deg_to_rad(game.eye.fov)*0.5)

func exercise(low: bool, towers: bool) -> void:
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	game = Scene.instantiate()
	game.tower_layout = towers
	game.origin_path = "user://tour-motion-test-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	if not save_dir.is_empty():
		game.origin_path = save_dir.path_join("motion-%s-%s" % [low,towers])
	game.automated = true
	root.add_child(game)
	game.set_physics_process(false)
	check(game.ready_to_save and game.low == low, "staged Sunrise Ballroom")
	if not game.ready_to_save:
		game.free()
		return
	check(game.field.towers == towers,"expected relief profile")
	if towers:
		# The tall recipe has a shallow central sightline. Start on the
		# east approach to the Express crest, clear of the guest key.
		game.tour.stage = 8
		game.tour.medals = 255
		game._load_stage()
		check(game.ready_to_save and game.field.towers and game.field.live_count==100000000,"fresh Express towers")
		var at := Vector2(5.95,8)
		game.eye.position = Vector3(at.x,1.64+game.field.footing(at),at.y)
	var tool := game.tool
	var model := tool.nozzle_head.get_parent() as Node3D
	var grip: Node3D
	for part in model.get_children():
		if part.scene_file_path.ends_with("vacuum-grip.glb"):
			grip = part
			break
	if not grip:
		check(false, "missing authored vacuum glove")
		game.free()
		return
	check(grip.scene_file_path.ends_with("vacuum-grip.glb"), "authored vacuum glove")
	var grip_rest := grip.transform
	var surfaces := gather_surfaces(model)
	check(surfaces.size() >= 8, "inspect all rigid and hose surfaces")
	var rest := project(tool.intake.global_position)
	var motion := 0.0
	var min_margin := INF
	var peak := 0
	var previous := rest
	var initial_x := game.eye.position.x
	game._resume()
	game.automated = false
	check(tool.equip_pending, "resume requests equip")
	# F aligns the real camera with reachable paper. Synthetic A/D and
	# left mouse then drive the normal _physics_process polling path.
	var locate := InputEventKey.new()
	locate.keycode = KEY_F
	locate.pressed = true
	game._input(locate)
	check(game.field.aim(game.eye.position,-game.eye.basis.z,4.5).is_finite(), "locate aims at paper")
	game._show_target(false,false)
	check(game.aim_indicator.visible and game.aim_indicator.position.is_equal_approx(
		game.field.aim(game.eye.position,-game.eye.basis.z,game.tour.reach())), "aim halo follows the live surface")
	if towers:
		# Locate can select any bearing. Align the strafe with world X
		# before asserting the signed displacement of A and D.
		game.eye.rotation = Vector3(-1.38,0,0)
	for tick in 156:
		match tick:
			42: hold(true)
			60: key(KEY_D,true)
			78:
				key(KEY_D,false)
				key(KEY_A,true)
			96:
				key(KEY_A,false)
				hold(false)
		if tick >= 60 and tick < 96:
			turn(2.0 if tick < 78 else -2.0)
		game._physics_process(DT)
		var at := project(tool.intake.global_position)
		var mid := tool.hose.get_blend_shape_value(0)
		var drawn := tool.hose.get_blend_shape_value(1)
		var weight := 0.5*mid+drawn
		var margin := clearance(surfaces,mid,drawn)
		min_margin = minf(min_margin,margin)
		peak = maxi(peak,game.view.flying)
		check(margin > 8.0,"aim clear at %d (%.2f px)"%[tick,margin])
		check(grip.transform == grip_rest,"grip seated")
		check(tool.nozzle_head.position.is_equal_approx(tool.nozzle_rest+tool.nozzle_draw*weight),"hose and nozzle move together")
		check(project(game.flight_target()).distance_to(at) < 0.01,"paper arrives at aperture")
		check(tool.suction_active == (tick >= 42 and tick < 96),"suction tracks synthetic input")
		if tick:
			motion = maxf(motion,previous.distance_to(at))
		previous = at
		match tick:
			42:
				var brush: Vector4 = game.view.ground_material.get_shader_parameter("brush")
				check(game.aim_indicator.visible and game.aim_indicator.position == game.field.last_hit,
					"halo on the actual first pulse")
				check(Vector2(brush.x,brush.y) == Vector2(game.field.last_hit.x,game.field.last_hit.z)
					and is_equal_approx(brush.z,game.tour.radius()), "projected footprint uses the collection radius")
			47:
				if not low:
					check(game.encore.suction.w >= 0.58, "pickup lighting stays up between pulses")
			0: check((tool.vacuum.transform == tool.vacuum_rest) == low,"equip lift or reduced motion")
			41: check(tool.vacuum.transform.is_equal_approx(tool.vacuum_rest),"equip settles")
			59:
				check(weight > 0.99 and tool.airflow.visible and at.y < rest.y-20,"mouth rises and wind starts")
				check(game.tour.removed > 0 and peak > 0,"confirmed paper enters flight")
			77:
				check(game.eye.position.x > initial_x+0.3,"right strafe")
				check(is_zero_approx(tool.sweep_load.y) if low else tool.sweep_load.y > 0.1,"right lean")
			95:
				check(absf(game.eye.position.x-initial_x) < 0.15,"left strafe")
				check(is_zero_approx(tool.sweep_load.y) if low else tool.sweep_load.y < -0.1,"left lean")
			99: check(weight > 0 and weight < 1 and tool.airflow.visible,"release eases")
	check(motion < 25,"bounded 60 Hz intake displacement")
	check(tool.suction_pose == 0 and tool.vacuum.transform == tool.vacuum_rest and previous.distance_to(rest)<0.01,"returns to rest")
	check(game.view.flying == 0 and not tool.airflow.visible and game.tour.removed == game.tour.bin,"flights drain and ledger matches")
	check(is_zero_approx(game.encore.suction.w), "work light fades after release")
	var before_walk := game.field.live_count
	game.eye.rotation = Vector3.ZERO
	key(KEY_W,true)
	var peak_eye := game.eye.position.y
	var clearance_y := INF
	for tick in 280:
		game._physics_process(DT)
		var p := game.eye.position
		peak_eye = maxf(peak_eye,p.y)
		clearance_y = minf(clearance_y,p.y-game.field.height(Vector2(p.x,p.z)))
	key(KEY_W,false)
	check(game.eye.position.z < -7 and peak_eye > 2.4 and clearance_y > 0.95, "cross live drifts with clear sightline")
	if towers:
		check(peak_eye > 5.8 and game.eye.position.y < peak_eye-1.0,"climb and descend the 4.50 m Express shoulder")
		check(game.playing and not game.field.lost_key,"route avoids guest key inspection")
	check(game.field.live_count == before_walk, "walking never consumes paper")
	check(not game.aim_indicator.visible, "no halo when looking past remaining scraps")
	print("Low=",low," towers=",towers," 156 ticks, minimum aim gap px=",min_margin," max intake step px=",motion," peak flights=",peak," collected IDs=",game.tour.removed," peak eye m=",peak_eye," min sightline m=",clearance_y)
	game.automated = true
	game.sound.stop_all()
	game.cleaner.set_active(false)
	game.music.set_process(false)
	for child in game.music.get_children():
		child.stop()
	game.free()

func run() -> void:
	await process_frame
	var mode := Input.mouse_mode
	for towers in [false,true]:
		exercise(false,towers)
		exercise(true,towers)
	check(Input.mouse_mode == mode and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		and not Input.is_physical_key_pressed(KEY_A) and not Input.is_physical_key_pressed(KEY_D),"inputs released")
	OS.delay_msec(150)
	await process_frame
	print("TOUR MOTION ", "PASS" if failures == 0 else "FAIL"," checks ",checks," failures ",failures)
	quit(1 if failures else 0)
