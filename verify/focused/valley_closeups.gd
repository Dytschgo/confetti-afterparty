extends SceneTree
## Close views of the small valley builds, the sky and the giant's rise.
##   python scripts/gpu_run.py -- --script res://verify/focused/valley_closeups.gd -- \
##     --out=<dir> [--low] [--reduced] [--only=<label part>]
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Mill = preload("res://game/factory/valley/mill.gd")
const DT := 1.0 / 60.0
var out := ""
var only := ""
var scene: Valley


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--only="): only = a.trim_prefix("--only=")
	if out.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func _shot(label: String, eye := Vector3.INF, target := Vector3.ZERO, fov := 70.0) -> void:
	if not only.is_empty() and not label.contains(only):
		return
	if eye.is_finite():
		scene.camera.fov = fov
		scene.camera.position = eye
		scene.camera.look_at(scene.to_global(target), Vector3.UP)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
	print("GALLERY view=%s draws=%d prims=%d" % [label,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var low := "--low" in args
	scene = Valley.new()
	scene.configure(0, low, low or "--reduced" in args)
	root.add_child(scene)
	scene.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await create_timer(1.0).timeout
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _shot("arrival")
	for item in scene.get_children():
		if item is CanvasLayer:
			item.hide()
	scene.banks.hide()
	scene.world.nozzle.hide()
	scene.world.advance(DT, 3.0)

	var mill := scene.world.factories[1]
	var core := mill.position + Mill.CORE
	mill.dial(0.68, 2)
	await _shot("core_play", core + Vector3(0.25, 1.73, 2.9), core + Vector3(0, 1.45, 0))
	await _shot("core_side", core + Vector3(2.2, 2.3, 2.6), core + Vector3(0, 0.9, 0))
	await _shot("core_dial", core + Vector3(0, 1.72, 2.35), core + Vector3(0, 1.63, 1.4), 50)
	mill.arm()
	scene.world.advance(DT, 3.1)
	await _shot("core_armed", core + Vector3(0.9, 2.6, 4.0), core + Vector3(0, 0.8, 0))

	await _shot("bridge_play", Vector3(3.2, 1.73, 34.6), Vector3(6.4, 0.5, 27))
	await _shot("bridge_close", Vector3(3.7, 1.6, 29.6), Vector3(5.9, 0.6, 26.6), 60)
	await _shot("bridge_outside", Vector3(12, 1.9, 36), Vector3(5.8, 0.2, 27), 50)
	await _shot("hedge_play", Vector3(5.4, 1.73, 64.5), Vector3(9.4, 0.4, 59.5))
	await _shot("hedge_close", Vector3(7.2, 1.35, 57.6), Vector3(9.4, 0.45, 55.6), 60)
	await _shot("hedge_road", Vector3(0, 1.73, 73), Vector3(0, 1.2, 50))
	for i in 4:
		var mouth: Vector3 = scene.Layout.outfall(i) + Vector3(0, 10.6, -4)
		await _shot("outfall_%d" % i, mouth + Vector3(3.5, -5.5, 8.5), mouth + Vector3(0, -0.6, -0.8), 55)
	var side: Vector3 = scene.Layout.outfall(1) + Vector3(0, 10.6, -4)
	await _shot("outfall_side", side + Vector3(9.5, -1.0, 3), side + Vector3(0, -0.4, -1.5), 45)
	await _shot("outfall_above", side + Vector3(6, 5.5, 5), side + Vector3(0, 0, -1.5), 50)
	await _shot("valley_wide", Vector3(0, 1.73, 60), Vector3(0, 9, 0), 80)
	await _shot("sky_north", Vector3(0, 1.73, 50), Vector3(-10, 30, 0), 80)
	await _shot("sky_south", Vector3(0, 1.73, 50), Vector3(20, 40, 80), 80)
	await _shot("sky_up", Vector3(0, 1.73, 50), Vector3(6, 60, 20), 90)

	scene.camera.fov = 70
	scene.trigger_test_detonate_all()
	scene._start_reveal(Valley.REVEAL_TIME)
	var total := ceili(Valley.REVEAL_TIME / DT)
	for i in total - 2:
		scene._physics_process(DT)
		if i in [int(total * 0.15), int(total * 0.4), int(total * 0.6), int(total * 0.8), int(total * 0.97)]:
			await _shot("rise_%02d" % roundi(100.0 * i / total))
	quit()
