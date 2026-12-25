extends SceneTree
## Close pictures of the Proprietor's limbs, his sword and the mountains, posed
## to the frame so two runs can be compared. Needs the real renderer:
## python scripts/gpu_run.py -- --resolution 1600x900 --script res://verify/focused/boss_models.gd -- --out=<dir> [--low]
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const DT := 1.0 / 60.0
var out := ""
var b: BossScene
var rig: BossScene.Rig
var lens: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


## `eye` and `at` are metres in his own frame, which stands at the origin.
func _shot(label: String, eye: Vector3, at: Vector3, fov := 40.0) -> void:
	lens.fov = fov
	lens.look_at_from_position(rig.global_position + eye, rig.global_position + at)
	lens.make_current()
	rig.fade_near(lens.global_position + Vector3(0, 0, 60))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
	print("GALLERY boss view=%s draws=%d prims=%d" % [label,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func _still(pose: StringName) -> void:
	rig.stop_move()
	rig.position = Vector3.ZERO
	rig.rotation = Vector3.ZERO
	rig.glide_velocity = Vector3.ZERO
	rig.set_pose(pose)
	for i in 120:
		rig.step(DT)


## Hold a move at `at` seconds, moving him as the fight would.
func _move(kind: StringName, at: float) -> void:
	_still(&"idle")
	rig.start_move(kind)
	while rig.move_time < at:
		var went := rig.step_move(DT)
		rig.position += rig.global_basis.z.normalized() * float(went.advance)
		rig.rotation.y += float(went.turn)
		rig.step(DT)


func _run() -> void:
	b = BossScene.new()
	b.configure(1000000000, OS.get_cmdline_user_args().has("--low"), true)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	current_scene = b
	while b._rig == null or b._hud == null:
		await process_frame
	await create_timer(0.5).timeout
	b.skip_intro()
	for i in 10:
		b.step(DT)
	b.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	b._hud.visible = false
	b._cleaner.visible = false
	rig = b._rig
	rig.reduced_motion = true
	lens = Camera3D.new()
	lens.near = 0.05
	lens.far = 1400.0
	b.add_child(lens)
	_still(&"idle")
	await _shot("legs_front", Vector3(0.9, 1.7, 5.2), Vector3(0.0, 1.25, 0.1))
	await _shot("legs_side", Vector3(-5.0, 1.5, 1.2), Vector3(0.0, 1.2, 0.0))
	await _shot("legs_back", Vector3(1.8, 1.4, -5.0), Vector3(0.0, 1.2, 0.0))
	await _shot("boot", Vector3(1.9, 0.9, 2.3), Vector3(0.6, 0.45, 0.5))
	await _shot("fight", Vector3(-1.6, 2.4, 9.5), Vector3(0.0, 2.4, 0.0), 60.0)
	var hilt: Vector3 = rig._weapon.global_position
	var point: Vector3 = rig.blade_segment()[1]
	var face: Vector3 = rig._weapon.global_basis.y.normalized()
	if face.y < 0.0: face = -face
	await _shot("sword", hilt.lerp(point, 0.42) + face * 4.6, hilt.lerp(point, 0.42), 42.0)
	await _shot("hilt", hilt + face * 1.3 + Vector3(-0.5, 0.2, 0.9), hilt + (point - hilt).normalized() * 0.25)
	for side in 2:
		var joint: Vector3 = rig.elbow(side)
		await _shot("elbow%d" % side, joint + Vector3(-1.9 if side == 0 else 1.9, 0.1, 0.9), joint)
		await _shot("elbow%d_back" % side, joint + Vector3(-0.6 if side == 0 else 0.6, 0.3, -2.0), joint)
	for pose: StringName in [&"stagger", &"arch", &"gather", &"plant", &"roar"]:
		_still(pose)
		await _shot("pose_" + pose, Vector3(1.6, 1.8, 6.6), Vector3(0.0, 1.8, 0.1), 45.0)
		await _shot("side_" + pose, Vector3(-5.6, 1.4, 0.8), Vector3(0.0, 1.2, 0.0))
	for beat: Array in [[&"overhead", 1.30], [&"thrust", 0.86], [&"thrust", 1.36], [&"leap", 0.56], [&"leap", 0.90], [&"retreat", 0.52], [&"spin", 1.1], [&"claw", 0.72], [&"cleave", 1.12]]:
		_move(beat[0], beat[1])
		var turn := rig.global_basis.orthonormalized()
		await _shot("move_%s_%d" % [beat[0], int(beat[1] * 100)], turn * Vector3(3.8, 1.8, 5.8), turn * Vector3(0.0, 1.8, 0.2), 48.0)
	# A walk, caught with one boot in the air.
	_still(&"idle")
	for i in 47:
		rig.glide_velocity = Vector3(0, 0, 2.2)
		rig.position.z += 2.2 * DT
		rig.step(DT)
	await _shot("walk", Vector3(3.6, 1.4, 4.6), Vector3(0.0, 1.2, 0.2))
	rig.stop_move()
	_still(&"idle")
	rig.visible = false
	for deg: int in [0, 90, 180, 270]:
		var way := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(deg))
		await _shot("peaks_%d" % deg, -way * 14.0 + Vector3(0, 2.2, 0), way * 60.0 + Vector3(0, 22.0, 0), 42.0)
	rig.visible = true
	rig.shatter()
	for i in 40:
		rig.step(DT)
	await _shot("shatter", Vector3(0.0, 2.2, 13.0), Vector3(0.0, 3.0, 0.0), 55.0)
	quit()
